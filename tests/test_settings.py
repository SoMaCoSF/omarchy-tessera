#!/usr/bin/env python3
# Tests for the serve settings surface (v0.13.0):
# bin/tessera-settings owns the schema for every setting the
# tesserax serve launch accepts; the panel edits through it
# (ui-state.json), bin/tessera-serve applies it at start and
# records what it applied (serve-launch.json), and
# bin/tessera-probe surfaces the applied values — the model
# card's max_model_len first among them, since that is the
# number every fleet chat surface budgets against.
#
# The chain is fixture-proved end to end against a STUB
# tesserax whose /v1/models card reports the max_model_len
# it was launched with: setting -> serve argv -> model card
# -> probe -> the consumer's read. No consumer change: the
# card is the contract, exactly as forma-chat's clamp and
# ryd-chat read it.
#
# Run: python3 -m unittest discover -s tests -v

import json
import os
import subprocess
import sys
import tempfile
import time
import unittest
import urllib.request

HERE = os.path.dirname(os.path.abspath(__file__))
PLUGIN = os.path.dirname(HERE)
BIN = os.path.join(PLUGIN, "bin")
SETTINGS = os.path.join(BIN, "tessera-settings")
SERVE = os.path.join(BIN, "tessera-serve")
PROBE = os.path.join(BIN, "tessera-probe")

STUB = r'''#!/usr/bin/env python3
import json, os, sys
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

rec = os.environ.get("TESSERA_STUB_DIR", "")
if rec:
    os.makedirs(rec, exist_ok=True)
    with open(os.path.join(rec, "invocations.log"), "a") as fh:
        fh.write(" ".join(sys.argv[1:]) + "\n")

args = sys.argv[1:]
if "--version" in args:
    print("tesserax 0.0.0-stub")
    sys.exit(0)
if "serve" not in args:
    sys.exit(0)

def opt(name, default=None):
    if name in args:
        i = args.index(name)
        if i + 1 < len(args):
            return args[i + 1]
    return default

ctx = int(opt("--max-model-len", "4096"))
port_file = opt("--port-file")
root = os.environ.get("TESSERA_STUB_MODEL_ROOT", "")

if rec:
    with open(os.path.join(rec, "serve-argv.txt"), "w") as fh:
        fh.write("\n".join(args) + "\n")
    with open(os.path.join(rec, "serve-env.txt"), "w") as fh:
        for key in sorted(os.environ):
            if key.startswith("TESSERA_") and key != "TESSERA_STUB_DIR":
                fh.write("%s=%s\n" % (key, os.environ[key]))

class H(BaseHTTPRequestHandler):
    def log_message(self, *a):
        pass
    def _json(self, payload):
        data = json.dumps(payload).encode()
        self.send_response(200)
        self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(data)))
        self.end_headers()
        self.wfile.write(data)
    def do_GET(self):
        if self.path == "/health":
            self._json({"status": "ok"})
        elif self.path == "/v1/models":
            card = {"id": "stub-model", "max_model_len": ctx}
            if root:
                card["root"] = root
            self._json({"data": [card]})
        elif self.path == "/version":
            self._json({"version": "0.0.0-stub"})
        else:
            self.send_response(404)
            self.end_headers()

srv = ThreadingHTTPServer(("127.0.0.1", 0), H)
if port_file:
    with open(port_file, "w") as fh:
        fh.write("%d\n" % srv.server_address[1])
print("ready: stub serve on %d" % srv.server_address[1], flush=True)
srv.serve_forever()
'''


class SettingsCase(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.mkdtemp(prefix="tessera-settings-")
        self.state_home = os.path.join(self.tmp, "state")
        self.tess_state = os.path.join(
            self.state_home, "omarchy", "tessera")
        os.makedirs(self.tess_state)
        self.stub_bin = os.path.join(self.tmp, "bin")
        os.makedirs(self.stub_bin)
        stub = os.path.join(self.stub_bin, "tesserax")
        with open(stub, "w", encoding="utf-8") as fh:
            fh.write(STUB)
        os.chmod(stub, 0o755)
        self.stub_rec = os.path.join(self.tmp, "stub")
        self.env = dict(os.environ)
        self.env["XDG_STATE_HOME"] = self.state_home
        self.env["HOME"] = self.tmp
        self.env.pop("TESSERA_STATE_DIR", None)
        self.env["PATH"] = self.stub_bin + os.pathsep \
            + self.env.get("PATH", "")
        self.env["TESSERA_STUB_DIR"] = self.stub_rec

    # ------------------------------------------------ verbs

    def settings(self, *args):
        out = subprocess.run(
            [sys.executable, SETTINGS] + list(args),
            capture_output=True, text=True, env=self.env,
            timeout=60)
        return out.returncode, json.loads(out.stdout)

    def serve(self, *args):
        out = subprocess.run(
            ["bash", SERVE] + list(args),
            capture_output=True, text=True, env=self.env,
            timeout=120)
        self.assertEqual(out.returncode, 0, out.stderr)
        return out.stdout

    def probe(self, recipe="qwen3-0.6b"):
        out = subprocess.run(
            ["bash", PROBE, recipe],
            capture_output=True, text=True, env=self.env,
            timeout=60)
        self.assertEqual(out.returncode, 0, out.stderr)
        return json.loads(out.stdout)

    def wait_serving(self):
        port_file = os.path.join(self.tess_state, "port")
        for _ in range(100):
            if os.path.isfile(port_file):
                with open(port_file) as fh:
                    port = int(fh.read().strip() or 0)
                if port:
                    try:
                        with urllib.request.urlopen(
                                "http://127.0.0.1:%d/health"
                                % port, timeout=2) as resp:
                            if resp.status == 200:
                                return port
                    except Exception:
                        pass
            time.sleep(0.2)
        self.fail("stub serve never came up")

    def stub_argv(self):
        path = os.path.join(self.stub_rec, "serve-argv.txt")
        if not os.path.isfile(path):
            return None
        with open(path) as fh:
            return fh.read().splitlines()

    def plant_hf_cache(self, native=32768):
        snap = os.path.join(
            self.tmp, ".cache", "huggingface", "hub",
            "models--Qwen--Qwen3-0.6B", "snapshots", "abc123")
        os.makedirs(snap)
        with open(os.path.join(snap, "config.json"), "w") as fh:
            json.dump({"max_position_embeddings": native}, fh)
        return snap


class TestSettingValidation(SettingsCase):
    def test_floor_refusal_names_the_floor(self):
        code, out = self.settings("set", "serveCtx", "1024")
        self.assertEqual(code, 1)
        self.assertFalse(out["ok"])
        self.assertIn("2048", out["error"])
        self.assertIn("floor", out["error"])
        # Nothing was stored.
        code, listing = self.settings("list")
        entry = [s for s in listing["settings"]
                 if s["key"] == "serveCtx"][0]
        self.assertIsNone(entry["value"])

    def test_ceiling_refusal_names_the_native_max(self):
        self.plant_hf_cache(32768)
        code, out = self.settings(
            "set", "serveCtx", "65536", "--recipe", "qwen3-0.6b")
        self.assertEqual(code, 1)
        self.assertIn("32768", out["error"])
        self.assertIn("native", out["error"])
        code, out = self.settings(
            "set", "serveCtx", "32768", "--recipe", "qwen3-0.6b")
        self.assertEqual(code, 0, out)
        self.assertTrue(out["ok"])

    def test_native_unreadable_means_no_invented_ceiling(self):
        code, listing = self.settings(
            "list", "--recipe", "qwen3-0.6b")
        self.assertIsNone(listing["facts"]["nativeContext"])
        self.assertEqual(listing["facts"]["serveDefaultCtx"],
                         4096)
        self.assertEqual(listing["facts"]["ctxFloor"], 2048)
        code, out = self.settings(
            "set", "serveCtx", "65536", "--recipe", "qwen3-0.6b")
        self.assertEqual(code, 0, out)

    def test_enum_and_typed_bounds(self):
        code, out = self.settings("set", "serveTask", "bogus")
        self.assertEqual(code, 1)
        self.assertIn("generate", out["error"])
        code, out = self.settings("set", "serveKvDtype", "fp8")
        self.assertEqual(code, 0, out)
        code, out = self.settings("set", "serveKvDtype", "int8")
        self.assertEqual(code, 1)
        code, out = self.settings("set", "serveSlots", "0")
        self.assertEqual(code, 1)
        self.assertIn("floor", out["error"])
        code, out = self.settings("set", "serveCtx", "abc")
        self.assertEqual(code, 1)
        self.assertIn("whole number", out["error"])

    def test_extra_flags_cannot_smuggle_a_typed_flag(self):
        code, out = self.settings(
            "set", "serveExtraFlags", "--max-model-len 99")
        self.assertEqual(code, 1)
        self.assertIn("--max-model-len", out["error"])
        self.assertIn("Context window", out["error"])
        code, out = self.settings(
            "set", "serveExtraFlags", "--api-key secret")
        self.assertEqual(code, 1)
        self.assertIn("secret", out["error"])
        code, out = self.settings(
            "set", "serveExtraFlags", "--parts 2")
        self.assertEqual(code, 0, out)

    def test_unset_restores_the_serve_default(self):
        self.settings("set", "serveCtx", "8192")
        code, out = self.settings("unset", "serveCtx")
        self.assertEqual(code, 0, out)
        code, listing = self.settings("list")
        entry = [s for s in listing["settings"]
                 if s["key"] == "serveCtx"][0]
        self.assertIsNone(entry["value"])
        self.assertEqual(entry["default"], 4096)


class TestLaunchChain(SettingsCase):
    def test_unset_means_no_flag_and_the_card_default(self):
        self.serve("start", "qwen3-0.6b", "auto")
        try:
            self.wait_serving()
            argv = self.stub_argv()
            self.assertIsNotNone(argv)
            self.assertNotIn("--max-model-len", argv)
            status = self.probe()
            # The card reports the serve's own default; the
            # probe surfaces it as the consumer's number.
            self.assertEqual(status["server"]["maxModelLen"],
                             4096)
            entry = [s for s in status["settings"]["settings"]
                     if s["key"] == "serveCtx"][0]
            self.assertEqual(entry["state"], "unset")
            with open(os.path.join(
                    self.tess_state, "serve-launch.json")) as fh:
                launch = json.load(fh)
            self.assertEqual(launch["settings"], {})
        finally:
            self.serve("stop")

    def test_setting_to_argv_to_card_to_probe(self):
        code, out = self.settings("set", "serveCtx", "8192")
        self.assertEqual(code, 0, out)
        self.serve("start", "qwen3-0.6b", "auto")
        try:
            self.wait_serving()
            argv = self.stub_argv()
            i = argv.index("--max-model-len")
            self.assertEqual(argv[i + 1], "8192")
            # The model card chain: the stub serve reports the
            # launched window on /v1/models, and the probe
            # surfaces it unchanged — the read forma-chat's
            # clamp and ryd-chat make, with no consumer change.
            status = self.probe()
            self.assertEqual(status["server"]["maxModelLen"],
                             8192)
            entry = [s for s in status["settings"]["settings"]
                     if s["key"] == "serveCtx"][0]
            self.assertEqual(entry["value"], 8192)
            self.assertEqual(entry["applied"], 8192)
            self.assertEqual(entry["state"], "applied")
            # A later change is pending until the restart.
            self.settings("set", "serveCtx", "16384")
            status = self.probe()
            entry = [s for s in status["settings"]["settings"]
                     if s["key"] == "serveCtx"][0]
            self.assertEqual(entry["state"], "pending")
            self.assertEqual(entry["applied"], 8192)
            self.assertGreaterEqual(
                status["settings"]["pendingCount"], 1)
            # The running serve still reports the launched
            # window: restart-to-apply, stated.
            self.assertEqual(status["server"]["maxModelLen"],
                             8192)
        finally:
            self.serve("stop")

    def test_env_setting_and_raw_flags_reach_the_launch(self):
        self.settings("set", "serveCtx", "8192")
        self.settings("set", "envDevice", "1")
        self.settings("set", "serveExtraFlags", "--parts 2")
        self.settings("set", "serveGuided", "true")
        self.serve("start", "qwen3-0.6b", "auto")
        try:
            self.wait_serving()
            argv = self.stub_argv()
            self.assertIn("--guided", argv)
            # Typed flags precede the raw field's tokens.
            self.assertLess(argv.index("--max-model-len"),
                            argv.index("--parts"))
            with open(os.path.join(
                    self.stub_rec, "serve-env.txt")) as fh:
                self.assertIn("TESSERA_DEVICE=1",
                              fh.read().splitlines())
        finally:
            self.serve("stop")

    def test_guard_backstop_refuses_a_hand_edited_state(self):
        self.plant_hf_cache(32768)
        with open(os.path.join(self.tess_state, "ui-state.json"),
                  "w") as fh:
            json.dump({"serveCtx": "999999"}, fh)
        out = self.serve("start", "qwen3-0.6b", "auto")
        self.assertIn("32768", out)
        # The stub was never spawned.
        self.assertIsNone(self.stub_argv())
        with open(os.path.join(
                self.tess_state, "logs", "serve.log")) as fh:
            self.assertIn("refused", fh.read())


class TestProbeFacts(SettingsCase):
    def test_native_context_read_from_the_models_own_config(self):
        snap = self.plant_hf_cache(32768)
        status = self.probe()
        facts = status["modelFacts"]
        self.assertEqual(facts["nativeContext"], 32768)
        self.assertIn("config.json", facts["nativeSource"])
        self.assertIn(snap, facts["nativeSource"])
        self.assertIsNotNone(status["settings"])
        keys = [s["key"] for s in status["settings"]["settings"]]
        self.assertIn("serveCtx", keys)
        self.assertIn("serveExtraFlags", keys)


class TestPanelShape(unittest.TestCase):
    def read(self, name):
        with open(os.path.join(PLUGIN, name),
                  encoding="utf-8") as fh:
            return fh.read()

    def test_panel_carries_the_settings_surface(self):
        panel = self.read("Panel.qml")
        self.assertIn('"Serve settings"', panel)
        self.assertIn("bin/tessera-settings", panel)
        self.assertIn("Restart serve to apply", panel)
        self.assertIn("pendingRestart", panel)
        # The restart rides the existing lifecycle verbs.
        self.assertIn("root.stopServer()", panel)
        self.assertIn("root.startServer()", panel)
        # Settings writes never ride the station-prefixed
        # panel-state route.
        self.assertNotIn('saveUi("serve', panel)

    def test_probe_qml_exposes_the_applied_values(self):
        probe = self.read("Probe.qml")
        self.assertIn("maxModelLen", probe)
        self.assertIn("serveSettings", probe)
        self.assertIn("nativeContext", probe)
        self.assertIn("settingsPending", probe)


if __name__ == "__main__":
    unittest.main()
