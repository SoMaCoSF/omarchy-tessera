#!/usr/bin/env python3
# Tests for the lane TALK verdict at its source (v0.12.2):
# bin/tessera-lane carries forma 0.4.4's connection contract
# — health, the model named, then one bounded minimal
# exchange through the lane's own chat path, plus the
# serve-log read — in the same words the consuming surfaces
# (forma, conversation) grade it with. The lane grades
# "serving" only when the exchange returns an answer.
#
# The check runs on the operator's acts, never on the
# probe's poll timer: bin/tessera-probe embeds the CACHED
# verdict (with its age) — asserted here against a fake
# tesserax server (stdlib http.server) and fixture state
# dirs.
#
# Run: python3 -m unittest discover -s tests -v

import json
import os
import socket
import subprocess
import sys
import tempfile
import threading
import unittest
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

HERE = os.path.dirname(os.path.abspath(__file__))
PLUGIN = os.path.dirname(HERE)
BIN = os.path.join(PLUGIN, "bin")
LANE = os.path.join(BIN, "tessera-lane")
PROBE = os.path.join(BIN, "tessera-probe")

TALK_PROMPT = "Reply with one word: ready"


class FakeLane(BaseHTTPRequestHandler):
    models = ["fake-model-1"]
    chat_mode = "answer"
    posts = []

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
        if self.path == "/health":
            self._json(200, {"status": "ok"})
        elif self.path == "/v1/models":
            self._json(200, {"data": [{"id": m}
                                      for m in FakeLane.models]})
        else:
            self.send_response(404)
            self.end_headers()

    def do_POST(self):
        length = int(self.headers.get("Content-Length") or 0)
        body = json.loads(self.rfile.read(length) or b"{}")
        FakeLane.posts.append((self.path, body))
        if FakeLane.chat_mode == "http500":
            self._json(500, {"error": "boom"})
        else:
            self._json(200, {"choices": [
                {"message": {"content": "ready"}}]})


class LaneCase(unittest.TestCase):
    def setUp(self):
        FakeLane.models = ["fake-model-1"]
        FakeLane.chat_mode = "answer"
        FakeLane.posts = []
        self.server = ThreadingHTTPServer(("127.0.0.1", 0),
                                          FakeLane)
        self.port = self.server.server_address[1]
        threading.Thread(target=self.server.serve_forever,
                         daemon=True).start()
        self.tmp = tempfile.mkdtemp(prefix="tessera-lane-")
        self.state_home = os.path.join(self.tmp, "state")
        self.tess_state = os.path.join(
            self.state_home, "omarchy", "tessera")
        os.makedirs(self.tess_state)
        with open(os.path.join(self.tess_state, "port"),
                  "w", encoding="utf-8") as fh:
            fh.write("%d\n" % self.port)
        self.env = dict(os.environ)
        self.env["XDG_STATE_HOME"] = self.state_home
        self.env.pop("TESSERA_STATE_DIR", None)
        self.env["HOME"] = self.tmp

    def tearDown(self):
        self.server.shutdown()
        self.server.server_close()

    def run_lane(self, *args):
        out = subprocess.run([sys.executable, LANE] + list(args),
                             capture_output=True, text=True,
                             env=self.env, timeout=60)
        self.assertEqual(out.returncode, 0, out.stderr)
        return json.loads(out.stdout)


class TestTalkCheck(LaneCase):
    def test_serving_only_when_the_exchange_answers(self):
        block = self.run_lane("check")
        self.assertEqual(block["state"], "serving")
        self.assertEqual(block["model"], "fake-model-1")
        self.assertIsNone(block["reason"])
        self.assertEqual(len(FakeLane.posts), 1)
        path, body = FakeLane.posts[0]
        self.assertEqual(path, "/v1/chat/completions")
        self.assertEqual(body["messages"][0]["content"],
                         TALK_PROMPT)
        self.assertEqual(body["max_tokens"], 32)
        # The cache lives in the tessera state dir, beside
        # the port file it graded.
        cache = os.path.join(self.tess_state, "lane-state.json")
        with open(cache, encoding="utf-8") as fh:
            record = json.load(fh)
        self.assertEqual(record["lane"]["state"], "serving")

    def test_http_failure_is_unreachable_model(self):
        FakeLane.chat_mode = "http500"
        block = self.run_lane("check")
        self.assertEqual(block["state"], "unreachable-model")
        self.assertEqual(
            block["reason"],
            "model unreachable: POST /v1/chat/completions "
            "on port %d answered HTTP 500" % self.port)
        self.assertIn("Start serve", block["remedy"])

    def test_status_before_any_check_is_unchecked(self):
        block = self.run_lane("status")
        self.assertEqual(block["state"], "unchecked")
        self.assertIsNone(block["checkedAt"])
        self.assertEqual(FakeLane.posts, [])

    def test_down_with_port_recorded(self):
        sock = socket.socket()
        sock.bind(("127.0.0.1", 0))
        dead = sock.getsockname()[1]
        sock.close()
        with open(os.path.join(self.tess_state, "port"),
                  "w", encoding="utf-8") as fh:
            fh.write("%d\n" % dead)
        block = self.run_lane("check")
        self.assertEqual(block["state"], "down")
        self.assertEqual(
            block["reason"],
            "no serve process: GET /health on port %d was "
            "refused — the Tessera server is not running" % dead)


class TestProbeEmbedding(LaneCase):
    def test_probe_carries_the_cached_verdict(self):
        self.run_lane("check")
        out = subprocess.run([PROBE], capture_output=True,
                             text=True, env=self.env, timeout=60)
        self.assertEqual(out.returncode, 0, out.stderr)
        status = json.loads(out.stdout)
        self.assertTrue(status["server"]["up"])
        self.assertEqual(status["lane"]["state"], "serving")
        self.assertEqual(status["lane"]["model"],
                         "fake-model-1")
        self.assertIsNotNone(status["lane"]["checkedAt"])


class TestPanelWiring(unittest.TestCase):
    def read(self, name):
        with open(os.path.join(PLUGIN, name),
                  encoding="utf-8") as fh:
            return fh.read()

    def test_talk_verdict_on_both_surfaces(self):
        self.assertIn("talk ", self.read("Panel.qml"))
        self.assertIn("Talk — ", self.read("Content.qml"))
        self.assertIn("Talk check", self.read("Content.qml"))

    def test_probe_carries_the_lane_views(self):
        probe_qml = self.read("Probe.qml")
        self.assertIn("bin/tessera-lane", probe_qml)
        self.assertIn("runLaneCheck", probe_qml)
        self.assertIn("laneState", probe_qml)


if __name__ == "__main__":
    unittest.main()
