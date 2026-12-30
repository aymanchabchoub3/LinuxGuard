import json
import os
from pathlib import Path
import tempfile
import threading
import unittest
from unittest.mock import patch
from urllib.error import HTTPError
from urllib.request import Request, urlopen
import io, tarfile

from backend import server


def sample_report():
    return {
        "tool": "LinuxGuard", "version": "0.3.0", "generated_at": "2026-12-30T10:00:00Z",
        "host": "fixture", "system": "Fake Linux", "privileges": "root",
        "controls": [
            {"id": cid, "module": module, "risk": risk,
             "status": "WARN" if cid == "FW-001" else "OK",
             "title": cid, "finding": "Fixture", "recommendation": "Review", "evidence": "fixture"}
            for cid, (module, risk) in server.CATALOG.items()
        ],
    }


class ValidationTests(unittest.TestCase):
    def test_invalid_machine(self):
        for host in ("-oProxyCommand=bad", "a;b", "foo/bar"):
            with self.assertRaises(server.ApiError):
                server.machine_input({"name": "VM", "mode": "ssh", "host": host, "username": "kali", "port": 22})

    def test_score_and_counts(self):
        result = server.normalize_report(sample_report(), {"id": "test", "name": "Test"}, "imported")
        self.assertEqual((result["ok"], result["warn"], result["unverifiable"], result["score"]), (11, 1, 0, 88))

    def test_duplicate_and_missing_controls(self):
        raw = sample_report()
        raw["controls"][1] = raw["controls"][0]
        with self.assertRaises(server.ApiError):
            server.normalize_report(raw, {"id": "test", "name": "Test"}, "imported")

    def test_archive_only_auditor_scripts(self):
        with tarfile.open(fileobj=io.BytesIO(server.auditor_archive()), mode="r:gz") as archive:
            self.assertEqual(set(archive.getnames()), {"auditor/linuxguard.sh", *["auditor/lib/" + x + ".sh" for x in ("common","users","ssh","network","firewall")]})

    def test_ssh_arguments(self):
        machine = server.machine_input({"name":"VM","mode":"ssh","host":"192.168.1.10","username":"kali","port":2222})
        args = server.ssh_args(machine)
        self.assertIn("StrictHostKeyChecking=yes", args)
        self.assertIn("BatchMode=yes", args)
        self.assertEqual(args[-2:], ["--", "192.168.1.10"])

    def test_remote_audit_uses_fixed_command(self):
        machine = dict(server.machine_input({"name":"VM","mode":"ssh","host":"192.168.1.10","username":"kali","port":2222}), id="r")
        with patch.object(server, "run_command", return_value=json.dumps(sample_report()).encode()) as command:
            record = server.audit(machine)
            args, payload = command.call_args.args
            self.assertEqual(args[-1], server.REMOTE_COMMAND)
            self.assertTrue(payload.startswith(b"\x1f\x8b"))
            self.assertEqual(record["source"], "ssh")

    def test_privileged_local_uses_only_installed_helper(self):
        raw = sample_report()
        raw["version"] = server.VERSION
        with patch.object(server, "run_command", return_value=json.dumps(raw).encode()) as command:
            record = server.audit(dict(id="local", name="Local", mode="local"), "privileged")
            command.assert_called_once_with(["sudo", "-n", "--", server.PRIVILEGED_HELPER])
            self.assertEqual((record["auditMode"], record["privileges"]), ("privileged", "root"))

    def test_privileged_ssh_does_not_send_archive(self):
        raw = sample_report()
        raw["version"] = server.VERSION
        machine = dict(server.machine_input({"name":"VM","mode":"ssh","host":"192.168.56.102","username":"kali","port":22}), id="r")
        with patch.object(server, "run_command", return_value=json.dumps(raw).encode()) as command:
            with patch.object(server, "auditor_archive", side_effect=AssertionError("No archive permitted")):
                record = server.audit(machine, "privileged")
            command.assert_called_once_with(server.ssh_args(machine) + [server.PRIVILEGED_COMMAND])
            self.assertEqual(record["source"], "ssh")

    def test_privileged_never_downgrades_silently(self):
        machine = dict(id="local", name="Local", mode="local")
        with patch.object(server, "run_command", side_effect=server.ApiError("sudo unavailable", 502)) as command:
            with self.assertRaisesRegex(server.ApiError, "Install the v0.4.0 helper"):
                server.audit(machine, "privileged")
            self.assertEqual(command.call_count, 1)
        for version, privilege in (("0.3.0", "root"), (server.VERSION, "normal user")):
            raw = dict(sample_report(), version=version, privileges=privilege)
            with patch.object(server, "run_command", return_value=json.dumps(raw).encode()):
                with self.assertRaisesRegex(server.ApiError, "non-root or incompatible"):
                    server.audit(machine, "privileged")

    def test_helper_rejects_arguments_without_running_auditor(self):
        import subprocess
        result = subprocess.run(["/bin/bash", str(server.ROOT / "scripts/privileged-audit.sh"), "unexpected"],
                                capture_output=True, text=True)
        self.assertNotEqual(result.returncode, 0)
        self.assertEqual(result.stdout, "")

    def test_real_local_auditor(self):
        record = server.audit(dict(id="local", name="Local", mode="local"))
        self.assertEqual(len(record["controls"]), 12)
        self.assertEqual(record["source"], "local")


class HttpTests(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.store = server.Store(Path(self.tmp.name) / "data")
        self.http = server.Server(("127.0.0.1", 0), self.store, server.ROOT / "frontend/dist/frontend/browser")
        self.worker = threading.Thread(target=self.http.serve_forever, daemon=True)
        self.worker.start()
        self.url = f"http://127.0.0.1:{self.http.server_port}"

    def tearDown(self):
        self.http.shutdown()
        self.http.server_close()
        self.worker.join()
        self.tmp.cleanup()

    def request(self, path, method="GET", data=None, headers=None):
        h = {"X-LinuxGuard":"1", "Content-Type":"application/json"}
        h.update(headers or {})
        payload = None if data is None else json.dumps(data).encode()
        with urlopen(Request(self.url + path, data=payload, method=method, headers=h), timeout=200) as response:
            return json.load(response)

    def test_complete_workflow(self):
        m = self.request("/api/machines","POST",{"name":"Kali test","mode":"local"})
        base = "/api/machines/" + m["id"]
        self.assertEqual(self.request(base + "/test", "POST")["status"], "online")
        created = self.request(base + "/audit", "POST")
        imported = self.request(base + "/import", "POST", sample_report())
        self.assertEqual(len(created["controls"]), 12)
        self.assertEqual(imported["score"], 88)
        self.assertEqual(len(self.request("/api/state")["history"]), 2)
        self.assertEqual(len(server.Store(Path(self.tmp.name)/"data").state()["history"]), 2)
        self.request(base, "DELETE")
        self.assertEqual(len(self.request("/api/state")["history"]), 2)
        self.request("/api/history", "DELETE")
        self.assertEqual(self.request("/api/state"), {"machines": [], "history": []})

    def test_security_headers(self):
        for headers in ({"X-LinuxGuard":""}, {"Origin":"https://untrusted.example"}, {"Host":"untrusted.example"}):
            with self.assertRaises(HTTPError) as err:
                self.request("/api/machines", "POST", {"name":"Test","mode":"local"}, headers)
            self.assertEqual(err.exception.code, 403)

    def test_bad_import(self):
        m = self.request("/api/machines","POST",{"name":"Local","mode":"local"})
        with self.assertRaises(HTTPError) as err:
            self.request("/api/machines/"+m["id"]+"/import","POST",{"controls":[]})
        self.assertEqual(err.exception.code, 400)

    def test_import_deduplicates_across_control_order_and_source(self):
        m = self.request("/api/machines", "POST", {"name":"VM", "mode":"local"})
        base = "/api/machines/" + m["id"]
        raw = sample_report()
        # Simulate a previously saved v0.3.0 live audit.
        previous = server.normalize_report(raw, m, "local")
        previous.pop("storedAt")
        previous.pop("auditMode")
        self.store.save(previous)
        raw["controls"].reverse()
        duplicate = self.request(base + "/import", "POST", raw)
        self.assertTrue(duplicate["duplicate"])
        self.assertEqual(duplicate["id"], previous["id"])
        self.assertEqual(len(self.request("/api/state")["history"]), 1)
        raw["controls"][0]["finding"] = "New evidence"
        changed = self.request(base + "/import", "POST", raw)
        self.assertNotEqual(changed["id"], previous["id"])
        self.assertIn("storedAt", changed)
        self.assertEqual(len(self.request("/api/state")["history"]), 2)

    def test_legacy_dashboard_export_can_be_imported(self):
        m = self.request("/api/machines", "POST", {"name":"VM", "mode":"local"})
        legacy = server.normalize_report(sample_report(), m, "local")
        legacy.pop("storedAt")
        legacy.pop("auditMode")
        legacy["score"] = 100
        imported = self.request("/api/machines/" + m["id"] + "/import", "POST", legacy)
        self.assertEqual(imported["source"], "imported")
        self.assertEqual(imported["score"], 88)
        self.assertEqual(imported["date"], legacy["date"])

    def test_import_same_report_on_different_machine(self):
        for name in ("VM1", "VM2"):
            m = self.request("/api/machines", "POST", {"name":name, "mode":"local"})
            self.request("/api/machines/" + m["id"] + "/import", "POST", sample_report())
        self.assertEqual(len(self.request("/api/state")["history"]), 2)

    def test_privileged_http_and_invalid_mode(self):
        m = self.request("/api/machines", "POST", {"name":"VM", "mode":"local"})
        base = "/api/machines/" + m["id"]
        with patch.object(server, "audit") as audit:
            audit.return_value = server.normalize_report(sample_report(), m, "local", "privileged")
            record = self.request(base + "/audit", "POST", {"mode":"privileged"})
            audit.assert_called_once_with(m, "privileged")
            self.assertEqual(record["auditMode"], "privileged")
        for payload in ({"mode":"root-shell"}, {"mode":"standard", "command":"id"}, ["privileged"]):
            with self.assertRaises(HTTPError) as err:
                self.request(base + "/audit", "POST", payload)
            self.assertEqual(err.exception.code, 400)
        self.assertEqual(len(self.request("/api/state")["history"]), 1)

    def test_head(self):
        for path in ("/", "/api/health"):
            with urlopen(Request(self.url + path, method="HEAD")) as response:
                self.assertEqual(response.status, 200)
                self.assertEqual(response.read(), b"")
                self.assertGreater(int(response.headers["Content-Length"]), 0)

    def test_ui_and_health(self):
        self.assertEqual(self.request("/api/health")["status"], "ok")
        with urlopen(self.url + "/history") as response:
            self.assertIn(b"app-root", response.read())


if __name__ == "__main__":
    unittest.main()
