"""LinuxGuard local lab API. Python standard library only."""
from __future__ import annotations

import argparse
import datetime as dt
import io
import ipaddress
import json
import mimetypes
import os
from pathlib import Path
import re
import sqlite3
import subprocess
import tarfile
import tempfile
import threading
import uuid
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from urllib.parse import unquote, urlsplit

ROOT = Path(__file__).resolve().parents[1]
AUDITOR = ROOT / "auditor"
MAX_BODY = 2_000_000
VERSION = "0.4.0"
PRIVILEGED_HELPER = "/opt/linuxguard-privileged-v040/run-audit"
PRIVILEGED_COMMAND = "sudo -n -- " + PRIVILEGED_HELPER
PENALTY = {"HIGH": 12, "MEDIUM": 6, "LOW": 2, "INFO": 0}
CATALOG = {
    "USR-001": ("users", "HIGH"), "USR-002": ("users", "HIGH"),
    "USR-003": ("users", "MEDIUM"), "USR-004": ("users", "HIGH"),
    "USR-005": ("users", "MEDIUM"), "NET-001": ("network", "MEDIUM"),
    "NET-002": ("network", "INFO"), "SSH-001": ("ssh", "HIGH"),
    "SSH-002": ("ssh", "MEDIUM"), "SSH-003": ("ssh", "HIGH"),
    "SSH-004": ("ssh", "LOW"), "FW-001": ("firewall", "HIGH"),
}
STATUSES = {"OK", "WARN", "UNVERIFIABLE"}
# SSH receives a fixed command and a tar archive containing only project scripts.
REMOTE_COMMAND = r'''set -eu
umask 077
work=$(mktemp -d)
trap 'rm -rf -- "$work"' EXIT
tar -xzf - -C "$work"
bash "$work/auditor/linuxguard.sh" --output "$work/report" >&2
cat "$work/report/report.json"
'''


class ApiError(Exception):
    def __init__(self, message, status=400):
        super().__init__(message)
        self.status = status


def clean_string(value, name, maximum=200, empty=False):
    if not isinstance(value, str) or len(value) > maximum or any(ord(c) < 32 for c in value):
        raise ApiError(f"Invalid {name}")
    value = value.strip()
    if not value and not empty:
        raise ApiError(f"{name} is required")
    return value


def machine_input(data):
    if not isinstance(data, dict):
        raise ApiError("Expected a machine object")
    name = clean_string(data.get("name"), "name", 40)
    mode = data.get("mode", "ssh")
    if mode not in ("local", "ssh"):
        raise ApiError("Unknown audit mode")
    if mode == "local":
        return dict(name=name, mode=mode, host="localhost", port=22,
                    username=os.environ.get("USER", "local"), keyPath="")
    host = clean_string(data.get("host"), "host", 253)
    try:
        ipaddress.ip_address(host)
    except ValueError:
        if not re.fullmatch(r"[A-Za-z0-9](?:[A-Za-z0-9.-]*[A-Za-z0-9])?", host):
            raise ApiError("Invalid host")
    username = clean_string(data.get("username"), "username", 64)
    if not re.fullmatch(r"[A-Za-z_][A-Za-z0-9_.-]*", username):
        raise ApiError("Invalid SSH username")
    port = data.get("port")
    if type(port) is not int or not 1 <= port <= 65535:
        raise ApiError("Invalid SSH port")
    key = clean_string(data.get("keyPath", ""), "key path", 1024, empty=True)
    return dict(name=name, mode=mode, host=host, port=port, username=username, keyPath=key)


def normalize_report(raw, machine, source, mode="imported"):
    if not isinstance(raw, dict) or raw.get("tool") != "LinuxGuard":
        raise ApiError("Not a LinuxGuard audit report")
    controls = raw.get("controls")
    if not isinstance(controls, list) or len(controls) != len(CATALOG):
        raise ApiError("Expected exactly 12 controls")
    seen = set()
    result = []
    counts = dict.fromkeys(STATUSES, 0)
    penalty = 0
    for c in controls:
        if not isinstance(c, dict):
            raise ApiError("Invalid control")
        cid = c.get("id")
        if not isinstance(cid, str) or cid not in CATALOG or cid in seen:
            raise ApiError("Unknown or duplicate control ID")
        module, risk = CATALOG[cid]
        status = c.get("status")
        if not isinstance(status, str) or status not in STATUSES or c.get("module") != module or c.get("risk") != risk:
            raise ApiError(f"Invalid control metadata: {cid}")
        item = dict(id=cid, module=module, risk=risk, status=status)
        for key in ("title", "finding", "recommendation", "evidence"):
            val = c.get(key)
            if not isinstance(val, str) or len(val) > 100_000:
                raise ApiError(f"Invalid {key} for {cid}")
            item[key] = val
        seen.add(cid)
        result.append(item)
        counts[status] += 1
        penalty += PENALTY[risk] * (1 if status == "WARN" else .5 if status == "UNVERIFIABLE" else 0)
    date = raw.get("generated_at")
    try:
        when = dt.datetime.fromisoformat(date.replace("Z", "+00:00"))
        if when.tzinfo is None:
            raise ValueError
    except (AttributeError, TypeError, ValueError):
        raise ApiError("Invalid report timestamp")
    meta = {k: clean_string(raw.get(k), k, 500, empty=True)
            for k in ("version", "host", "system", "privileges")}
    return dict(id=str(uuid.uuid4()), machineId=machine["id"], machineName=machine["name"],
                date=when.astimezone(dt.timezone.utc).isoformat(), ok=counts["OK"], warn=counts["WARN"],
                unverifiable=counts["UNVERIFIABLE"], score=max(0, int(100 - penalty + .5)),
                controls=result, source=source, auditMode=mode,
                storedAt=dt.datetime.now(dt.timezone.utc).isoformat(), **meta)


def normalize_import(raw, machine):
    if (isinstance(raw, dict) and "tool" not in raw and
            all(k in raw for k in ("id", "machineId", "machineName", "date", "controls"))):
        # v0.3 dashboard export used the stored record rather than the CLI envelope.
        raw = dict(raw, tool="LinuxGuard", generated_at=raw["date"])
    return normalize_report(raw, machine, "imported")


def report_identity(record):
    # Ignore storage metadata and source; the same report can arrive by import or live audit.
    fields = ("machineId", "date", "version", "host", "system", "privileges")
    return (*[record.get(k) for k in fields],
            sorted(record["controls"], key=lambda control: control["id"]))


class Store:
    def __init__(self, directory):
        directory = Path(directory)
        directory.mkdir(mode=0o700, parents=True, exist_ok=True)
        self.path = directory / "linuxguard.sqlite3"
        with self.connect() as db:
            db.executescript("""
                CREATE TABLE IF NOT EXISTS machines (id TEXT PRIMARY KEY, data TEXT NOT NULL);
                CREATE TABLE IF NOT EXISTS audits (id TEXT PRIMARY KEY, date TEXT NOT NULL, data TEXT NOT NULL);
            """)
        self.path.chmod(0o600)

    def connect(self):
        return sqlite3.connect(self.path, timeout=10)

    def state(self):
        with self.connect() as db:
            return {
                "machines": [json.loads(row[0]) for row in db.execute("SELECT data FROM machines ORDER BY rowid")],
                "history": [json.loads(row[0]) for row in db.execute("SELECT data FROM audits ORDER BY date DESC, rowid DESC")],
            }

    def add(self, data):
        machine = dict(machine_input(data), id=str(uuid.uuid4()), sshStatus="unknown", auditing=False)
        with self.connect() as db:
            db.execute("INSERT INTO machines VALUES (?,?)", (machine["id"], json.dumps(machine)))
        return machine

    def machine(self, mid):
        with self.connect() as db:
            row = db.execute("SELECT data FROM machines WHERE id=?", (mid,)).fetchone()
        if not row:
            raise ApiError("Machine not found", 404)
        return json.loads(row[0])

    def remove(self, mid):
        with self.connect() as db:
            if not db.execute("DELETE FROM machines WHERE id=?", (mid,)).rowcount:
                raise ApiError("Machine not found", 404)

    def save(self, record, deduplicate=False):
        with self.connect() as db:
            if deduplicate:
                db.execute("BEGIN IMMEDIATE")
                identity = report_identity(record)
                for (data,) in db.execute("SELECT data FROM audits WHERE date=? ORDER BY rowid", (record["date"],)):
                    previous = json.loads(data)
                    if report_identity(previous) == identity:
                        return dict(previous, duplicate=True)
            db.execute("INSERT INTO audits VALUES (?,?,?)", (record["id"], record["date"], json.dumps(record)))
        return record

    def clear(self):
        with self.connect() as db:
            db.execute("DELETE FROM audits")


def ssh_args(machine):
    args = ["ssh", "-F", "/dev/null", "-o", "BatchMode=yes", "-o", "ConnectTimeout=10",
            "-o", "StrictHostKeyChecking=yes", "-o", "ForwardAgent=no", "-o", "ClearAllForwardings=yes",
            "-o", "RequestTTY=no", "-o", "ServerAliveInterval=15", "-o", "ServerAliveCountMax=2"]
    if machine["keyPath"]:
        key = Path(machine["keyPath"]).expanduser().resolve()
        # Do not let browser requests choose arbitrary files as SSH identities.
        if not key.is_relative_to((Path.home() / ".ssh").resolve()) or not key.is_file():
            raise ApiError("SSH identity must be an existing file inside the backend user's ~/.ssh")
        args += ["-o", "IdentitiesOnly=yes", "-i", str(key)]
    return args + ["-p", str(machine["port"]), "-l", machine["username"], "--", machine["host"]]


def run_command(args, payload=None, timeout=180):
    try:
        completed = subprocess.run(args, input=b"" if payload is None else payload, stdout=subprocess.PIPE, stderr=subprocess.PIPE,
                                   timeout=timeout, check=False)
    except FileNotFoundError as exc:
        raise ApiError(f"Required program not installed: {args[0]}", 503) from exc
    except subprocess.TimeoutExpired as exc:
        raise ApiError("Audit or SSH connection timed out", 504) from exc
    if completed.returncode != 0:
        detail = completed.stderr.decode("utf-8", "replace").strip()[-700:]
        raise ApiError(f"Command failed ({completed.returncode}): {detail or 'check the target and prerequisites'}", 502)
    if len(completed.stdout) > MAX_BODY:
        raise ApiError("Report exceeds size limit", 502)
    return completed.stdout


def auditor_archive():
    buffer = io.BytesIO()
    with tarfile.open(fileobj=buffer, mode="w:gz") as archive:
        for file in (AUDITOR / "linuxguard.sh", *sorted((AUDITOR / "lib").glob("*.sh"))):
            archive.add(file, arcname=str(file.relative_to(ROOT)), recursive=False)
    return buffer.getvalue()


def audit(machine, mode="standard"):
    if mode not in ("standard", "privileged"):
        raise ApiError("Unknown audit mode")
    if mode == "privileged":
        args = (["sudo", "-n", "--", PRIVILEGED_HELPER] if machine["mode"] == "local"
                else ssh_args(machine) + [PRIVILEGED_COMMAND])
        try:
            raw = run_command(args)
        except ApiError as exc:
            raise ApiError("Privileged audit unavailable or failed. Install the v0.4.0 helper on the target "
                           "for the audit account (docs/privileged-audit.md). " + str(exc), exc.status) from exc
    elif machine["mode"] == "local":
        with tempfile.TemporaryDirectory(prefix="linuxguard-") as temp:
            run_command(["bash", str(AUDITOR / "linuxguard.sh"), "--output", temp])
            raw = (Path(temp) / "report.json").read_bytes()
    else:
        raw = run_command(ssh_args(machine) + [REMOTE_COMMAND], auditor_archive())
    try:
        if len(raw) > MAX_BODY:
            raise ValueError
        record = normalize_report(json.loads(raw), machine, machine["mode"], mode)
        if mode == "privileged" and (record["privileges"] != "root" or record["version"] != VERSION):
            raise ApiError("Helper returned a non-root or incompatible report; reinstall v0.4.0", 502)
        return record
    except (ValueError, UnicodeError) as exc:
        raise ApiError("Auditor did not produce valid JSON", 502) from exc


class Server(ThreadingHTTPServer):
    daemon_threads = True

    def __init__(self, addr, store, static):
        self.store = store
        self.static = Path(static).resolve()
        self.audit_slots = threading.BoundedSemaphore(2)
        super().__init__(addr, Handler)


class Handler(BaseHTTPRequestHandler):
    server: Server

    def log_message(self, fmt, *args):
        print("[LinuxGuard]", fmt % args)

    def allowed(self, mutation=False):
        # Local desktop service only: no cross-origin callers or DNS rebinding.
        host = self.headers.get("Host", "")
        if not re.fullmatch(r"(localhost|127\.0\.0\.1)(:[0-9]+)?", host):
            raise ApiError("Invalid Host", 403)
        origin = self.headers.get("Origin")
        allowed = {f"http://{host}", "http://localhost:4200", "http://127.0.0.1:4200"}
        if origin and origin not in allowed:
            raise ApiError("Cross-origin request denied", 403)
        if mutation and self.headers.get("X-LinuxGuard") != "1":
            raise ApiError("Missing request header", 403)

    def respond(self, payload, status=200):
        data = json.dumps(payload, ensure_ascii=False).encode("utf-8")
        self.send_response(status)
        self.send_header("Content-Type", "application/json; charset=utf-8")
        self.send_header("Cache-Control", "no-store")
        self.send_header("X-Content-Type-Options", "nosniff")
        self.send_header("Content-Length", str(len(data)))
        self.end_headers()
        if self.command != "HEAD":
            self.wfile.write(data)

    def body(self):
        if self.headers.get_content_type() != "application/json":
            raise ApiError("Expected application/json", 415)
        try:
            size = int(self.headers.get("Content-Length", "0"))
        except ValueError:
            raise ApiError("Invalid content length")
        if not 0 < size <= MAX_BODY:
            raise ApiError("Invalid request size", 413)
        try:
            return json.loads(self.rfile.read(size))
        except (ValueError, UnicodeError):
            raise ApiError("Invalid JSON")

    def dispatch(self):
        self.allowed(self.command not in ("GET", "HEAD"))
        path = urlsplit(self.path).path
        store = self.server.store
        if self.command in ("GET", "HEAD"):
            if path == "/api/health":
                return self.respond({"status": "ok", "version": VERSION})
            if path == "/api/state":
                return self.respond(store.state())
            if not path.startswith("/api/"):
                return self.static_file(path)
        elif self.command == "POST":
            if path == "/api/machines":
                return self.respond(store.add(self.body()), 201)
            m = re.fullmatch(r"/api/machines/([a-f0-9-]+)/(test|audit|import)", path)
            if m:
                machine = store.machine(m[1])
                action = m[2]
                if action == "import":
                    saved = store.save(normalize_import(self.body(), machine), deduplicate=True)
                    return self.respond(saved, 200 if saved.get("duplicate") else 201)
                if action == "test":
                    if machine["mode"] == "ssh":
                        run_command(ssh_args(machine) + ["true"], timeout=20)
                    return self.respond({"status": "online"})
                mode = "standard"
                if self.headers.get("Content-Length", "0") != "0":
                    data = self.body()
                    if not isinstance(data, dict) or data.keys() - {"mode"}:
                        raise ApiError("Expected an audit mode")
                    mode = data.get("mode", "standard")
                    if mode not in ("standard", "privileged"):
                        raise ApiError("Unknown audit mode")
                if not self.server.audit_slots.acquire(blocking=False):
                    raise ApiError("Two audits are already running; try again shortly", 429)
                try:
                    return self.respond(store.save(audit(machine, mode)), 201)
                finally:
                    self.server.audit_slots.release()
        elif self.command == "DELETE":
            if path == "/api/history":
                store.clear()
                return self.respond({"ok": True})
            m = re.fullmatch(r"/api/machines/([a-f0-9-]+)", path)
            if m:
                store.remove(m[1])
                return self.respond({"ok": True})
        raise ApiError("Not found", 404)

    def static_file(self, path):
        static = self.server.static
        file = (static / unquote(path).lstrip("/")).resolve()
        if not file.is_relative_to(static):
            raise ApiError("Not found", 404)
        if not file.is_file():
            if Path(path).suffix:
                raise ApiError("Not found", 404)
            file = static / "index.html"
        if not file.is_file():
            raise ApiError("Frontend not built: run npm ci and npm run build in frontend/", 503)
        data = file.read_bytes()
        self.send_response(200)
        self.send_header("Content-Type", mimetypes.guess_type(file)[0] or "application/octet-stream")
        self.send_header("X-Content-Type-Options", "nosniff")
        self.send_header("Content-Length", str(len(data)))
        self.end_headers()
        if self.command != "HEAD":
            self.wfile.write(data)

    def handle_request(self):
        try:
            self.dispatch()
        except ApiError as exc:
            self.respond({"error": str(exc)}, exc.status)
        except (BrokenPipeError, ConnectionResetError):
            pass
        except Exception as exc:
            print("[LinuxGuard] request error:", type(exc).__name__, str(exc))
            self.respond({"error": "Internal error; see backend terminal"}, 500)

    do_GET = do_HEAD = do_POST = do_DELETE = handle_request


def main():
    parser = argparse.ArgumentParser(description="LinuxGuard local dashboard server")
    parser.add_argument("--port", type=int, default=8000)
    parser.add_argument("--host", default="127.0.0.1")
    parser.add_argument("--data", type=Path, default=ROOT / "output" / "backend")
    parser.add_argument("--static", type=Path, default=ROOT / "frontend" / "dist" / "frontend" / "browser")
    args = parser.parse_args()
    if os.geteuid() == 0:
        parser.error("Do not run the web server with sudo. Use the optional installed audit helper.")
    os.umask(0o077)
    server = Server((args.host, args.port), Store(args.data), args.static)
    print(f"LinuxGuard ready: http://{args.host}:{args.port}", flush=True)
    try:
        server.serve_forever()
    except KeyboardInterrupt:
        pass
    finally:
        server.server_close()


if __name__ == "__main__":
    main()
