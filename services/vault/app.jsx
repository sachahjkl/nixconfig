import { createSignal } from "solid-js";
import { render } from "solid-js/web";
import h from "solid-js/h";
import {
  startAuthentication,
  startRegistration,
} from "@simplewebauthn/browser";

const [stage, setStage] = createSignal("login");
const [message, notify] = createSignal("");
const [busy, setBusy] = createSignal(false);
const [results, setResults] = createSignal();
const [selected, select] = createSignal();
const [shown, show] = createSignal(new Map());
let worker, timer, groups, search, folder, request;
let deadline = 0;
const expirations = new Set();

function lock() {
  request?.abort();
  worker?.terminate();
  worker = groups = search = folder = request = null;
  clearTimeout(timer);
  for (const id of expirations) clearTimeout(id);
  expirations.clear();
  show(new Map());
  select(null);
  setResults(null);
  notify("");
  setBusy(false);
  setStage("login");
  document.querySelectorAll("input").forEach((field) => {
    field.value = "";
  });
}
function activity() {
  if (!worker) return;
  if (deadline && Date.now() >= deadline) return lock();
  deadline = Date.now() + 120000;
  clearTimeout(timer);
  timer = setTimeout(lock, 120000);
}
for (const event of ["pointerdown", "keydown", "wheel", "touchstart"])
  window.addEventListener(event, activity, { passive: true });
window.addEventListener("pagehide", lock);
document.addEventListener("visibilitychange", () => {
  if (document.hidden && worker) lock();
});
async function post(action, body, signal) {
  const response = await fetch("/access/" + action, {
    method: "POST",
    headers: { "Content-Type": "application/json" },
    body: JSON.stringify(body),
    credentials: "omit",
    redirect: "error",
    cache: "no-store",
    signal,
  });
  if (!response.ok) throw new Error(String(response.status));
  return response;
}
async function authenticate(action) {
  if (busy() || stage() !== "login") return;
  const field = document.getElementById("site");
  if (action !== "login" && !field.reportValidity()) return;
  setBusy(true);
  notify("");
  const controller = new AbortController();
  request = controller;
  try {
    let response = post(
      action,
      action === "login" ? {} : { password: field.value },
      controller.signal,
    );
    field.value = "";
    response = await response;
    if (action !== "password") {
      const { ticket, options } = await response.json();
      const credential = await (
        action === "login" ? startAuthentication : startRegistration
      )({ optionsJSON: options });
      response = await post(
        "finish",
        { ticket, credential },
        controller.signal,
      );
      if (action === "enroll") {
        notify("Passkey added. Sign in with it now.");
        return;
      }
    }
    const bytes = await response.arrayBuffer();
    if (controller.signal.aborted || document.hidden) return;
    if (response.headers.get("content-type") !== "application/octet-stream")
      throw Error();
    worker = new Worker("/reader.js");
    worker.onmessage = receive;
    worker.onerror = () => {
      lock();
      notify("The reader could not start.");
    };
    worker.postMessage({ type: "load", bytes }, [bytes]);
    deadline = 0;
    activity();
    setStage("unlock");
  } catch (error) {
    if (!controller.signal.aborted)
      notify(
        {
          409: "No available passkey. Use the site password.",
          429: "Too many attempts. Try again in a minute.",
          503: "The vault is not ready. Check the server setup.",
        }[error.message] || "Sign-in failed or cancelled. Try again.",
      );
  } finally {
    if (controller === request) setBusy(false);
  }
}
function unlock() {
  if (busy()) return;
  const field = document.getElementById("master");
  if (!field.reportValidity()) return;
  notify("");
  setBusy(true);
  worker.postMessage({ type: "unlock", password: field.value });
  field.value = "";
}
function find(offset = 0) {
  select(null);
  show(new Map());
  worker.postMessage({
    type: "search",
    query: search?.value || "",
    group: folder?.value || "",
    offset,
  });
}
function receive({ data }) {
  if (this !== worker) return;
  if (Date.now() >= deadline) return lock();
  switch (data.type) {
    case "error":
      setBusy(false);
      notify(
        data.action === "unlock"
          ? "Cannot unlock. Check the master password and database format."
          : "This item could not be opened.",
      );
      break;
    case "open":
      setBusy(false);
      groups = data.groups;
      setStage("browse");
      find();
      break;
    case "results":
      setResults(data);
      break;
    case "detail":
      show(new Map());
      select(data);
      notify("");
      break;
    case "value": {
      if (selected()?.id !== data.id) return;
      show(new Map(shown()).set(data.name, data.value));
      const handle = setTimeout(
        () => {
          expirations.delete(handle);
          if (selected()?.id === data.id) hide(data.name);
        },
        Math.min(20000, (data.expires || Infinity) - Date.now()),
      );
      expirations.add(handle);
      break;
    }
    case "file": {
      const link = document.createElement("a");
      link.download = data.name.replace(/[\\/]/g, "_");
      link.href = URL.createObjectURL(
        new Blob([data.bytes], { type: "application/octet-stream" }),
      );
      link.click();
      setTimeout(() => URL.revokeObjectURL(link.href), 1000);
      break;
    }
  }
}
function hide(name) {
  const next = new Map(shown());
  next.delete(name);
  show(next);
}
function inputKey(action) {
  return (e) => {
    if (e.key === "Enter" && !e.isComposing) action();
  };
}
function login() {
  return (
    <section class="card">
      <small>01 / SITE ACCESS</small>
      <h1>Personal vault</h1>
      <p>Sign in to get the encrypted database.</p>
      <button
        class="primary"
        disabled={busy}
        onClick={() => authenticate("login")}
      >
        Use a passkey
      </button>
      <label for="site">Site password</label>
      <input
        id="site"
        type="password"
        autocomplete="current-password"
        required
        maxlength="1024"
        onKeyDown={inputKey(() => authenticate("password"))}
      />
      <button disabled={busy} onClick={() => authenticate("password")}>
        Sign in with password
      </button>
      <button
        class="plain"
        disabled={busy}
        onClick={() => authenticate("enroll")}
      >
        Add a passkey using the site password
      </button>
    </section>
  );
}
function master() {
  return (
    <section class="card">
      <small>02 / LOCAL UNLOCK</small>
      <h1>Unlock KeePass</h1>
      <p>
        Your browser unlocks this copy locally. Switching tabs or two minutes of
        inactivity locks it.
      </p>
      <label for="master">KeePass master password</label>
      <input
        id="master"
        type="password"
        autocomplete="off"
        data-kpxc-skip="true"
        required
        onKeyDown={inputKey(unlock)}
      />
      <button class="primary" disabled={busy} onClick={unlock}>
        {() => (busy() ? "Unlocking…" : "Unlock database")}
      </button>
      <button class="plain" onClick={lock}>
        Cancel
      </button>
    </section>
  );
}
function list() {
  const page = results();
  if (!page) return null;
  return (
    <div>
      <div class="bar">
        <small>{page.total} entries</small>
        <button
          disabled={page.offset === 0}
          onClick={() => find(page.offset - 50)}
        >
          Previous
        </button>
        <button
          disabled={page.offset + 50 >= page.total}
          onClick={() => find(page.offset + 50)}
        >
          Next
        </button>
      </div>
      {page.hits.map((item) => (
        <button
          class="row"
          onClick={() => worker.postMessage({ type: "select", id: item.id })}
        >
          <strong>{item.title}</strong>
          <span>{item.username}</span>
        </button>
      ))}
    </div>
  );
}
function detail() {
  const item = selected();
  if (!item) return null;
  return (
    <article>
      <button
        class="plain"
        onClick={() => {
          select(null);
          show(new Map());
        }}
      >
        ← All results
      </button>
      <small>{item.groupName}</small>
      <h2>{item.title}</h2>
      <p>{item.tags.join(" · ")}</p>
      {item.fields.map((field) => {
        const value = () => field.value ?? shown().get(field.name);
        return (
          <section class="field">
            <small>{field.otp ? "One-time code" : field.name}</small>
            <div class="content">{() => value() ?? "••••••••"}</div>
            {field.value == null ? (
              <button
                onClick={() =>
                  value() != null
                    ? hide(field.name)
                    : worker.postMessage({
                        type: "reveal",
                        id: item.id,
                        name: field.name,
                      })
                }
              >
                {() => (value() != null ? "Hide" : "Show")}
              </button>
            ) : null}
            <button
              disabled={() => value() == null}
              onClick={async () => {
                try {
                  await navigator.clipboard.writeText(value());
                  notify("Copied. Locking does not clear the clipboard.");
                } catch {
                  notify("Clipboard unavailable.");
                }
              }}
            >
              Copy
            </button>
          </section>
        );
      })}
      {item.files.map((name) => (
        <button
          class="row"
          onClick={() =>
            worker.postMessage({ type: "file", id: item.id, name })
          }
        >
          Download · {name}
        </button>
      ))}
    </article>
  );
}
function browse() {
  return (
    <section class="workspace">
      <header>
        <h1>Personal vault</h1>
        <small>READ ONLY</small>
        <button onClick={lock}>Lock</button>
      </header>
      <div class="grid">
        <aside class={() => (selected() ? "collapsed" : "")}>
          <input
            ref={(el) => {
              search = el;
            }}
            type="search"
            aria-label="Search"
            placeholder="Search titles, accounts, tags…"
            autocomplete="off"
            onInput={() => find()}
          />
          <select
            ref={(el) => {
              folder = el;
            }}
            aria-label="Group"
            onChange={() => find()}
          >
            <option value="">All groups</option>
            {groups.map((name) => (
              <option value={name}>{name}</option>
            ))}
          </select>
          {list}
        </aside>
        {detail}
      </div>
    </section>
  );
}
render(
  () => (
    <div>
      {() =>
        stage() === "login"
          ? login()
          : stage() === "unlock"
            ? master()
            : browse()
      }
      <div role="status">{message}</div>
    </div>
  ),
  document.getElementById("vault"),
);
