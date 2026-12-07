"""Tests de dzvents_sync.py contre un faux serveur Domoticz (API events)."""
import json
import re
import sys
import tempfile
import threading
import unittest
import urllib.parse
from http.server import BaseHTTPRequestHandler, HTTPServer
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent.parent))
import dzvents_sync  # noqa: E402


class FakeDomoticz(BaseHTTPRequestHandler):
    events = {}  # id -> dict(name, interpreter, type, xml, status)

    def log_message(self, *a):
        pass

    def _reply(self, payload):
        data = json.dumps(payload).encode()
        self.send_response(200)
        self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(data)))
        self.end_headers()
        self.wfile.write(data)

    def _handle(self, p):
        ev = FakeDomoticz.events
        if p["evparam"] == "list":
            return {"status": "OK", "result": [
                {"id": i, "name": e["name"], "eventstatus": e["status"]} for i, e in ev.items()]}
        if p["evparam"] == "load":
            e = ev[p["event"]]
            return {"status": "OK", "result": [{"id": p["event"], "name": e["name"], "xmlstatement": e["xml"],
                                                "eventstatus": e["status"], "interpreter": e["interpreter"],
                                                "type": e["type"]}]}
        if p["evparam"] == "create":
            eid = p["eventid"] or str(len(ev) + 1)
            ev[eid] = {"name": p["name"], "interpreter": p["interpreter"], "type": p["eventtype"],
                       "xml": p["xml"], "status": p["eventstatus"]}
            return {"status": "OK"}
        return {"status": "ERR"}

    def do_GET(self):
        q = urllib.parse.urlparse(self.path)
        self._reply(self._handle({k: v[0] for k, v in urllib.parse.parse_qs(q.query).items()}))

    def do_POST(self):
        body = self.rfile.read(int(self.headers["Content-Length"])).decode()
        fields = dict(re.findall(r'name="([^"]+)"\r\n\r\n(.*?)\r\n--', body, re.S))
        self._reply(self._handle(fields))


class SyncTest(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.srv = HTTPServer(("127.0.0.1", 0), FakeDomoticz)
        threading.Thread(target=cls.srv.serve_forever, daemon=True).start()
        cls.url = f"http://127.0.0.1:{cls.srv.server_port}"

    @classmethod
    def tearDownClass(cls):
        cls.srv.shutdown()

    def setUp(self):
        FakeDomoticz.events = {
            "1": {"name": "Scene_1", "interpreter": "dzVents", "type": "Scene", "xml": "return 1\n", "status": "0"},
            "2": {"name": "Ui_Only", "interpreter": "dzVents", "type": "All", "xml": "return 'ui'\n", "status": "1"},
            "3": {"name": "Legacy", "interpreter": "Lua", "type": "All", "xml": "x", "status": "1"},
        }
        self.tmp = tempfile.TemporaryDirectory()
        self.repo = Path(self.tmp.name) / "repo"
        self.repo.mkdir()
        self.addCleanup(self.tmp.cleanup)

    def run_cli(self, *args):
        return dzvents_sync.main(["--url", self.url, *args])

    def test_import_creates_updates_and_backs_up(self):
        (self.repo / "Scene_1.lua").write_text("return 2\n")
        (self.repo / "New.lua").write_text("return 'new'\n")
        bk = Path(self.tmp.name) / "bk"
        self.assertEqual(self.run_cli("import", "--src", str(self.repo), "--backup-dir", str(bk)), 0)
        ev = FakeDomoticz.events
        self.assertEqual(ev["1"]["xml"], "return 2\n")
        self.assertEqual((ev["1"]["status"], ev["1"]["type"]), ("0", "Scene"))  # état et type préservés
        self.assertEqual((bk / "Scene_1.lua").read_text(), "return 1\n")
        new = [e for e in ev.values() if e["name"] == "New"][0]
        self.assertEqual((new["status"], new["interpreter"]), ("1", "dzVents"))
        self.assertIn("Ui_Only", [e["name"] for e in ev.values()])  # jamais de suppression

    def test_dry_run_writes_nothing(self):
        (self.repo / "Scene_1.lua").write_text("return 2\n")
        self.run_cli("import", "--src", str(self.repo), "--dry-run")
        self.assertEqual(FakeDomoticz.events["1"]["xml"], "return 1\n")

    def test_export_only_dzvents_and_no_delete(self):
        (self.repo / "Keep.lua").write_text("keep")
        self.assertEqual(self.run_cli("export", "--dest", str(self.repo)), 0)
        self.assertEqual((self.repo / "Ui_Only.lua").read_text(), "return 'ui'\n")
        self.assertTrue((self.repo / "Keep.lua").exists())
        self.assertFalse((self.repo / "Legacy.lua").exists())

    def test_diff_exit_code(self):
        (self.repo / "Scene_1.lua").write_text("return 1\r\n")  # CRLF toléré
        (self.repo / "Ui_Only.lua").write_text("return 'ui'\n")
        self.assertEqual(self.run_cli("diff", "--src", str(self.repo)), 0)
        (self.repo / "Ui_Only.lua").write_text("autre\n")
        self.assertEqual(self.run_cli("diff", "--src", str(self.repo)), 1)

    def test_unreachable(self):
        (self.repo / "A.lua").write_text("a")
        self.assertEqual(dzvents_sync.main(["--url", "http://127.0.0.1:1", "diff", "--src", str(self.repo)]), 2)


if __name__ == "__main__":
    unittest.main()
