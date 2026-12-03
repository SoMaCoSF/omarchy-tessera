#!/usr/bin/env python3
# Tests for the Infomarchy token tie-in in bin/tessera-ask
# (SOM-DOC-11071 phase 4): a completed ask folds its lane
# usage into the projection Infomarchy's collector reads —
# <XDG_STATE_HOME>/omarchy/agents/usage/somacomarchy-tessera
# .json, normalizeUsage's shape. RECORD-FIRST (v0.13.1): the
# record is kept by model whether or not the tracker plugin
# is seated — seating controls only readership, so an absent
# tracker still writes the projection (the agents-usage dir
# is created if absent). The writer's cumulative ledger
# lives in the tessera state dir; the receipt rides the
# ask's own mem record (mem.jsonl). A lane payload with no
# usage receipts "lane reported no usage" and writes nothing.
#
# Window pressure does not apply on this surface: the ask
# path reads only the model id from GET /v1/models — no
# model card, no capacity, no prompt estimate, no budget —
# so the projection is totals-only (limits [], local-totals
# status text). The fixture asserts exactly that shape.
#
# The ask runs against a fake Tessera serve (stdlib
# http.server) with fixture HOME / XDG dirs.
#
# Run: python3 -m unittest discover -s tests -v

import json
import os
import shutil
import subprocess
import tempfile
import threading
import time
import unittest
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

HERE = os.path.dirname(os.path.abspath(__file__))
PLUGIN = os.path.dirname(HERE)
ASK = os.path.join(PLUGIN, "bin", "tessera-ask")


class FakeServe(BaseHTTPRequestHandler):
    usage_payload = {"prompt_tokens": 700,
                     "completion_tokens": 300}
    model_id = "fake-model-1"

    def log_message(self, *args):
        pass

    def _json(self, code, payload):
        data = json.dumps(payload).encode("utf-8")
        self.send_response(code)
        self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(data)))
        self.end_headers()
        self.wfile.write(data)

    def do_GET(self):
        if self.path == "/v1/models":
            self._json(200, {"data": [{"id": self.model_id}]})
        elif self.path == "/version":
            self._json(200, {"version": "test-build"})
        else:
            self.send_response(404)
            self.end_headers()

    def do_POST(self):
        length = int(self.headers.get("Content-Length") or 0)
        self.rfile.read(length)
        payload = {"choices": [{"message": {"content": "ready"},
                                "finish_reason": "stop"}]}
        if self.usage_payload is not None:
            payload["usage"] = dict(self.usage_payload)
        self._json(200, payload)


class AskCase(unittest.TestCase):
    def setUp(self):
        FakeServe.usage_payload = {"prompt_tokens": 700,
                                   "completion_tokens": 300}
        FakeServe.model_id = "fake-model-1"
        self.server = ThreadingHTTPServer(("127.0.0.1", 0),
                                          FakeServe)
        self.port = self.server.server_address[1]
        threading.Thread(target=self.server.serve_forever,
                         daemon=True).start()
        self.tmp = tempfile.TemporaryDirectory(
            prefix="tessera-ask-")
        root = self.tmp.name
        self.xdg_state = os.path.join(root, "xdg-state")
        self.xdg_config = os.path.join(root, "xdg-config")
        self.env = dict(os.environ)
        self.env["HOME"] = root
        self.env["XDG_STATE_HOME"] = self.xdg_state
        self.env["XDG_CONFIG_HOME"] = self.xdg_config
        self.usage_file = os.path.join(
            self.xdg_state, "omarchy", "agents", "usage",
            "somacomarchy-tessera.json")
        self.mem_file = os.path.join(
            self.xdg_state, "omarchy", "tessera", "mem.jsonl")

    def tearDown(self):
        self.server.shutdown()
        self.server.server_close()
        self.tmp.cleanup()

    def seat_tracker(self):
        os.makedirs(os.path.join(
            self.xdg_config, "omarchy", "plugins",
            "nixfred.infomarchy"))

    def ask(self, prompt="make the flange stronger"):
        out = subprocess.run([ASK, str(self.port), prompt],
                             capture_output=True, text=True,
                             env=self.env, timeout=60)
        self.assertEqual(out.returncode, 0, out.stderr)
        return out.stdout

    def projection(self):
        with open(self.usage_file) as fh:
            return json.load(fh)

    def last_mem_body(self):
        with open(self.mem_file) as fh:
            lines = [line for line in fh if line.strip()]
        return json.loads(lines[-1])["body"]


class InfomarchyUsageTests(AskCase):
    def test_completed_ask_writes_the_projection(self):
        self.seat_tracker()
        reply = self.ask()
        self.assertIn("ready", reply)
        receipt = self.last_mem_body()["infomarchy"]
        self.assertTrue(receipt["written"], receipt)
        self.assertEqual(receipt["model"], "fake-model-1")
        self.assertEqual(receipt["inputTokens"], 700)
        self.assertEqual(receipt["outputTokens"], 300)
        self.assertEqual(receipt["file"], self.usage_file)
        proj = self.projection()
        self.assertEqual(proj["schemaVersion"], 1)
        self.assertEqual(proj["id"], "somacomarchy-tessera")
        self.assertEqual(proj["name"], "Tessera panel")
        self.assertTrue(proj["ready"])
        self.assertEqual(proj["todayPrompts"], 1)
        self.assertEqual(proj["totalPrompts"], 1)
        self.assertEqual(proj["todaySessions"], 1)
        self.assertEqual(proj["totalSessions"], 1)
        self.assertEqual(proj["todayTotalTokens"], 1000)
        self.assertEqual(proj["todayTokensByModel"],
                         {"fake-model-1": 1000})
        self.assertEqual(proj["modelUsage"], {"fake-model-1": {
            "inputTokens": 700, "outputTokens": 300,
            "cacheReadInputTokens": 0,
            "cacheCreationInputTokens": 0}})
        self.assertEqual(proj["modelSessions"],
                         {"fake-model-1": 1})
        today = time.strftime("%Y-%m-%d", time.localtime())
        self.assertEqual(proj["recentDays"],
                         [{"date": today, "messageCount": 1000}])
        # Totals-only: this surface knows no window (see the
        # module header), so no meter and no pressure text.
        self.assertEqual(proj["limits"], [])
        self.assertEqual(
            proj["usageStatusText"],
            "local session totals from the Tessera lane; "
            "not subscription limits")

    def test_asks_accumulate_one_session_per_day(self):
        self.seat_tracker()
        self.ask("one")
        self.ask("two")
        proj = self.projection()
        self.assertEqual(proj["totalPrompts"], 2)
        self.assertEqual(proj["todayPrompts"], 2)
        self.assertEqual(proj["todayTotalTokens"], 2000)
        self.assertEqual(proj["totalSessions"], 1)
        self.assertEqual(
            proj["modelUsage"]["fake-model-1"]["inputTokens"],
            1400)
        self.assertEqual(
            proj["modelUsage"]["fake-model-1"]["outputTokens"],
            600)

    def test_absent_tracker_still_writes_the_projection(self):
        # Record-first (v0.13.1): no tracker seated — the
        # record is kept anyway; seating is readership only.
        reply = self.ask()
        self.assertIn("ready", reply)
        self.assertTrue(os.path.exists(self.usage_file))
        receipt = self.last_mem_body()["infomarchy"]
        self.assertTrue(receipt["written"], receipt)
        self.assertEqual(receipt["model"], "fake-model-1")
        self.assertEqual(receipt["inputTokens"], 700)
        self.assertEqual(receipt["outputTokens"], 300)
        proj = self.projection()
        self.assertEqual(proj["todayPrompts"], 1)
        self.assertEqual(proj["totalPrompts"], 1)
        self.assertEqual(proj["todayTotalTokens"], 1000)
        self.assertEqual(proj["todayTokensByModel"],
                         {"fake-model-1": 1000})

    def test_two_models_accumulate_under_separate_keys(self):
        # The ledger/projection key by the model id read from
        # GET /v1/models at ask time: a model swap yields two
        # keys with separated totals.
        self.ask("one")
        FakeServe.model_id = "fake-model-2"
        FakeServe.usage_payload = {"prompt_tokens": 100,
                                   "completion_tokens": 50}
        self.ask("two")
        proj = self.projection()
        self.assertEqual(proj["totalPrompts"], 2)
        self.assertEqual(proj["todayTotalTokens"], 1150)
        self.assertEqual(proj["todayTokensByModel"],
                         {"fake-model-1": 1000,
                          "fake-model-2": 150})
        self.assertEqual(proj["modelUsage"], {
            "fake-model-1": {
                "inputTokens": 700, "outputTokens": 300,
                "cacheReadInputTokens": 0,
                "cacheCreationInputTokens": 0},
            "fake-model-2": {
                "inputTokens": 100, "outputTokens": 50,
                "cacheReadInputTokens": 0,
                "cacheCreationInputTokens": 0}})
        # Session grain is per-day, not per-model (v1 grain in
        # the writer): one session for the day across both.
        self.assertEqual(proj["totalSessions"], 1)
        receipt = self.last_mem_body()["infomarchy"]
        self.assertTrue(receipt["written"], receipt)
        self.assertEqual(receipt["model"], "fake-model-2")

    def test_no_usage_receipts_lane_reported_no_usage(self):
        FakeServe.usage_payload = None
        self.seat_tracker()
        reply = self.ask()
        self.assertIn("ready", reply)
        self.assertFalse(os.path.exists(self.usage_file))
        self.assertEqual(self.last_mem_body()["infomarchy"],
                         {"written": False,
                          "reason": "lane reported no usage"})

    def test_real_collector_reads_the_projection(self):
        repo = os.environ.get(
            "INFOMARCHY_REPO",
            os.path.expanduser(
                "~/workspace/harvest/infomarchy/pin-13cc1f9"))
        bun = shutil.which("bun") or (
            "/opt/hatch-image/bin/bun"
            if os.path.isfile("/opt/hatch-image/bin/bun")
            else None)
        if not bun or not os.path.isfile(
                os.path.join(repo, "collector.ts")):
            self.skipTest("the real Infomarchy collector is not "
                          "on this machine (bun + pin required)")
        self.seat_tracker()
        self.ask()
        home = os.path.join(self.tmp.name, "collector-home")
        os.makedirs(home)
        env = dict(os.environ)
        env.update({
            "HOME": home, "XDG_STATE_HOME": self.xdg_state,
            "PATH": os.pathsep.join(
                [os.path.dirname(bun), "/usr/bin", "/bin"]),
            "INFOMARCHY_SKIP_GITHUB": "1",
            "INFOMARCHY_SKIP_GIT_REFRESH": "1",
            "INFOMARCHY_SKIP_EXTERNAL_IP": "1"})
        out = subprocess.run(
            [bun, "--preload",
             os.path.join(repo, "tests", "collector-offline.ts"),
             os.path.join(repo, "collector.ts"), "--id", "bg"],
            capture_output=True, text=True, timeout=180, env=env)
        self.assertEqual(out.returncode, 0, out.stderr)
        frames = [json.loads(line) for line in
                  out.stdout.splitlines() if line.strip()]
        snapshot = json.loads("".join(
            f.get("data", "") for f in frames
            if f.get("type") == "chunk"))
        row = snapshot["ai"]["usage"]["somacomarchy-tessera"]
        self.assertEqual(row["name"], "Tessera panel")
        self.assertTrue(row["hasTokenData"])
        self.assertEqual(row["models"][0]["id"], "fake-model-1")
        self.assertEqual(row["models"][0]["lifetimeTokens"], 1000)
        self.assertEqual(row["models"][0]["todayTokens"], 1000)
        self.assertEqual(row["limits"], [])
        self.assertEqual(
            row["usageStatusText"],
            "local session totals from the Tessera lane; "
            "not subscription limits")


if __name__ == "__main__":
    unittest.main()
