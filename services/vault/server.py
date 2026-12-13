"""Serve one encrypted snapshot after a single owner authentication."""

import json
import os
import secrets
import sys
import threading
import time
from collections import deque
from getpass import getpass
from pathlib import Path

from argon2 import PasswordHasher
from argon2.exceptions import VerificationError
from flask import Flask, abort, request, send_from_directory
from waitress import serve
from webauthn import (
    generate_authentication_options,
    generate_registration_options,
    options_to_json,
    verify_authentication_response,
    verify_registration_response,
)
from webauthn.helpers import base64url_to_bytes, bytes_to_base64url
from webauthn.helpers.exceptions import WebAuthnException
from webauthn.helpers.structs import (
    AuthenticatorSelectionCriteria,
    PublicKeyCredentialDescriptor,
    UserVerificationRequirement,
)

RP = "vault.sacha.house"
ORIGIN = "https://" + RP
STATE = Path("/data/VaultAuth")
SNAPSHOT = Path("/run/vault-snapshot/current.kdbx")
HASH = PasswordHasher(time_cost=3, memory_cost=65536, parallelism=2)
UV = UserVerificationRequirement.REQUIRED


def replace(path, text):
    temp = path.with_suffix(".tmp")
    with temp.open("w") as stream:
        stream.write(text)
        stream.flush()
        os.fsync(stream.fileno())
    temp.replace(path)


def setup(state):
    if not sys.stdin.isatty():
        raise SystemExit("Use an interactive terminal.")
    password = getpass("New site password (not your KeePass password): ")
    if not 16 <= len(password) <= 1024 or password != getpass(
        "Confirm site password: "
    ):
        raise SystemExit(
            "Use at least 16 characters and enter the same password twice."
        )
    replace(state / "password", HASH.hash(password))
    print("Site password saved. Open " + ORIGIN + " to enroll a passkey.")


def create_app(state, snapshot, assets):
    app = Flask(__name__, static_folder=None)
    app.config.update(MAX_CONTENT_LENGTH=65536, TRUSTED_HOSTS=[RP])
    lock = threading.Lock()
    password_slot = threading.Lock()
    attempts = deque()
    starts = deque()
    challenges = {}
    password_file = state / "password"
    key_file = state / "keys.json"

    def keys():
        return json.loads(key_file.read_text()) if key_file.exists() else {}

    def limit(bucket, count):
        now = time.monotonic()
        while bucket and now - bucket[0] > 60:
            bucket.popleft()
        if len(bucket) >= count:
            abort(429)
        bucket.append(now)

    def check_password(body):
        candidate = body.get("password")
        if not isinstance(candidate, str) or not 1 <= len(candidate) <= 1024:
            abort(403)
        if not password_slot.acquire(blocking=False):
            abort(429)
        try:
            limit(attempts, 8)
            try:
                HASH.verify(password_file.read_text(), candidate)
            except VerificationError:
                abort(403)
        finally:
            password_slot.release()

    def deliver():
        if not snapshot.is_file():
            abort(503)
        return app.response_class(
            snapshot.read_bytes(), mimetype="application/octet-stream"
        )

    @app.after_request
    def headers(response):
        response.headers.update(
            {
                "Cache-Control": "no-store",
                "X-Content-Type-Options": "nosniff",
                "X-Frame-Options": "DENY",
                "Referrer-Policy": "no-referrer",
                "Cross-Origin-Opener-Policy": "same-origin",
                "Cross-Origin-Resource-Policy": "same-origin",
                "Strict-Transport-Security": "max-age=31536000",
                "Permissions-Policy": "camera=(), microphone=(), geolocation=()",
                "Content-Security-Policy": (
                    "default-src 'none'; script-src 'self' 'wasm-unsafe-eval'; "
                    "worker-src 'self'; style-src 'self'; font-src 'self'; connect-src 'self'; "
                    "frame-ancestors 'none'; form-action 'none'; base-uri 'none'"
                ),
            }
        )
        if request.path == "/reader.js":
            response.headers["Content-Security-Policy"] = (
                "default-src 'none'; script-src 'wasm-unsafe-eval'"
            )
        return response

    @app.get("/")
    @app.get("/<filename>")
    def page(filename="index.html"):
        if filename not in {
            "index.html",
            "app.js",
            "reader.js",
            "style.css",
            "fira-code-latin-wght-normal.woff2",
            "fira-code-latin-ext-wght-normal.woff2",
            "OFL.txt",
        }:
            abort(404)
        return send_from_directory(assets, filename, conditional=False, etag=False)

    @app.post("/access/<action>")
    def access(action):
        if request.headers.get("Origin") != ORIGIN or not request.is_json:
            abort(403)
        if not password_file.is_file():
            abort(503)
        body = request.get_json()
        if not isinstance(body, dict):
            abort(400)
        if action in ("password", "enroll"):
            check_password(body)
            if action == "password":
                return deliver()

        with lock:
            now = time.monotonic()
            if action in ("enroll", "login"):
                limit(starts, 60)
                for key in list(challenges):
                    if challenges[key][0] <= now:
                        del challenges[key]
                descriptors = [
                    PublicKeyCredentialDescriptor(id=base64url_to_bytes(k))
                    for k in keys()
                ]
                if action == "enroll":
                    options = generate_registration_options(
                        rp_id=RP,
                        rp_name="Personal vault",
                        user_id=b"owner",
                        user_name="Owner",
                        authenticator_selection=AuthenticatorSelectionCriteria(
                            user_verification=UV
                        ),
                        exclude_credentials=descriptors,
                    )
                else:
                    if not descriptors:
                        abort(409)
                    options = generate_authentication_options(
                        rp_id=RP, allow_credentials=descriptors, user_verification=UV
                    )
                ticket = secrets.token_urlsafe(32)
                challenges[ticket] = (
                    now + 120,
                    action,
                    options.challenge,
                    password_file.stat().st_ino,
                )
                return {
                    "ticket": ticket,
                    "options": json.loads(options_to_json(options)),
                }

            if action != "finish":
                abort(404)
            ticket = body.get("ticket")
            item = challenges.pop(ticket, None) if isinstance(ticket, str) else None
            credential = body.get("credential")
            if (
                not item
                or item[0] <= now
                or item[3] != password_file.stat().st_ino
                or not isinstance(credential, dict)
            ):
                abort(403)
            args = {
                "credential": credential,
                "expected_origin": ORIGIN,
                "expected_rp_id": RP,
                "expected_challenge": item[2],
                "require_user_verification": True,
            }
            saved = keys()
            try:
                if item[1] == "enroll":
                    result = verify_registration_response(**args)
                    name = bytes_to_base64url(result.credential_id)
                    if name in saved or len(saved) >= 12:
                        abort(409)
                    saved[name] = {
                        "key": bytes_to_base64url(result.credential_public_key),
                        "count": result.sign_count,
                    }
                    replace(key_file, json.dumps(saved))
                    return {"registered": True}
                record = saved[credential["id"]]
                assertion = verify_authentication_response(
                    **args,
                    credential_public_key=base64url_to_bytes(record["key"]),
                    credential_current_sign_count=record["count"],
                )
                if bytes_to_base64url(assertion.credential_id) != credential["id"]:
                    abort(403)
                if assertion.new_sign_count != record["count"]:
                    record["count"] = assertion.new_sign_count
                    replace(key_file, json.dumps(saved))
            except (WebAuthnException, ValueError, TypeError, KeyError, AttributeError):
                abort(403)
        return deliver()

    return app


if __name__ == "__main__":
    os.umask(0o077)
    if sys.argv[1:] == ["setup"]:
        setup(STATE)
    else:
        serve(
            create_app(STATE, SNAPSHOT, Path(sys.argv[1])),
            host="127.0.0.1",
            port=18764,
            max_request_body_size=65536,
            channel_timeout=30,
            expose_tracebacks=False,
        )
