"""Exercise both access methods and the browser reader with a disposable KDBX."""

import os
import subprocess
import tempfile
import threading
from pathlib import Path

import server
from pykeepass import create_database
from pykeepass.kdbx_parsing.kdbx4 import kdf_uuids
from werkzeug.serving import make_server

with tempfile.TemporaryDirectory() as work:
    state = Path(work)
    snapshot = state / "example.kdbx"
    db = create_database(str(snapshot), password="fixture-master")
    params = db.kdbx.header.value.dynamic_header.kdf_parameters.data.dict
    params["$UUID"].value = kdf_uuids["argon2id"]
    group = db.add_group(db.root_group, "Travel")
    entry = db.add_entry(group, "City hotel", "Visitor", "fixture-password")
    entry.tags = ["Weekend"]
    entry.otp = "otpauth://totp/Test?secret=JBSWY3DPEHPK3PXP"
    entry.add_attachment(db.add_binary(b"example"), "receipt.txt")
    db.save()
    original = snapshot.read_bytes()
    credentials = state / "credentials"
    credentials.mkdir()
    os.environ["CREDENTIALS_DIRECTORY"] = str(credentials)
    (state / "password").write_text(server.HASH.hash("ignored-local-password"))
    try:
        server.create_app(state, snapshot, Path(os.environ["ASSETS"]))
    except FileNotFoundError:
        pass
    else:
        raise AssertionError("The reader started without its systemd credential")
    password_hash = credentials / "password-hash"
    password_hash.write_text(server.HASH.hash("fixture-site-password") + "\n")
    app = server.create_app(state, snapshot, Path(os.environ["ASSETS"]))
    client = app.test_client()
    origin = server.ORIGIN

    def login(password, source=origin):
        return client.post(
            origin + "/access/password",
            headers={"Origin": source},
            json={"password": password},
        )

    assert login("ignored-local-password").status_code == 403
    assert login("fixture-site-password", "https://example.net").status_code == 403
    assert login("wrong").status_code == 403
    assert client.get(origin + "/example.kdbx").status_code == 404
    assert client.get(origin + "/access/password").status_code == 405
    assert login("fixture-site-password").data == original
    server.RP = "localhost"
    with make_server(
        "127.0.0.1", 0, server.create_app(state, snapshot, Path(os.environ["ASSETS"]))
    ) as http:
        server.ORIGIN = f"http://localhost:{http.server_port}"
        thread = threading.Thread(target=http.serve_forever, daemon=True)
        thread.start()
        try:
            subprocess.run(["node", "test.mjs", server.ORIGIN], check=True, timeout=60)
        finally:
            http.shutdown()
            thread.join(5)
    assert original == snapshot.read_bytes()
    password_hash.write_text(server.HASH.hash("rotated-site-password"))
    origin = server.ORIGIN
    client = server.create_app(
        state, snapshot, Path(os.environ["ASSETS"])
    ).test_client()
    assert login("fixture-site-password", origin).status_code == 403
    assert login("rotated-site-password", origin).data == original
    options = client.post(origin + "/access/login", headers={"Origin": origin}, json={})
    assert options.status_code == 200
    assert options.get_json()["options"]["allowCredentials"]
