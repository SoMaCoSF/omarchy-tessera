#!/usr/bin/env python3
# Tests for the security posture block (SOM-DOC-11073,
# docs/SECURITY-POSTURE.md): bin/tessera-probe carries the
# audited standing of the serve at the pinned upstream as a
# `posture` object, so fleet surfaces (the Infomarchy
# incorporation first) read it as data.
#
# The load-bearing assertion is the consistency one: the
# posture's bind host must equal the --host value on
# bin/tessera-serve's launch line. The audit's claim and the
# wiring's fact are held to the same value by this suite —
# if the guard ever launches on another host, the test
# fails, not the claim.
#
# Run: python3 -m unittest discover -s tests -v

import getpass
import json
import os
import re
import subprocess
import tempfile
import unittest

HERE = os.path.dirname(os.path.abspath(__file__))
PLUGIN = os.path.dirname(HERE)
BIN = os.path.join(PLUGIN, "bin")
DOC = os.path.join(PLUGIN, "docs", "SECURITY-POSTURE.md")

PIN_COMMIT = "d2b4fc54ebda1a1d0a1aba39376265ecfcbbf0f0"
WEIGHTS = "Qwen/Qwen3-0.6B@c1899de289a04d12100db370d81485cdf75e47ca"


def run_probe(state_home, port=None):
    state_dir = os.path.join(state_home, "omarchy", "tessera")
    os.makedirs(state_dir, exist_ok=True)
    if port is not None:
        with open(os.path.join(state_dir, "port"), "w") as f:
            f.write("%d\n" % port)
    env = dict(os.environ)
    env["HOME"] = state_home
    env["XDG_STATE_HOME"] = state_home
    out = subprocess.run(
        [os.path.join(BIN, "tessera-probe")],
        capture_output=True, text=True, env=env, timeout=60,
    )
    assert out.returncode == 0, out.stderr
    return json.loads(out.stdout)


class PostureBlock(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.tmp = tempfile.mkdtemp(prefix="posture-fixture-")
        cls.probe = run_probe(cls.tmp, port=44337)
        cls.posture = cls.probe.get("posture")

    def test_block_present_and_shaped(self):
        self.assertIsInstance(self.posture, dict)
        for key in ("audit", "doc", "upstream", "bind", "serveUser",
                    "defaultModel", "egress", "telemetry",
                    "toolExecution"):
            self.assertIn(key, self.posture)

    def test_audit_pointer(self):
        self.assertEqual(self.posture["audit"],
                         "docs/SECURITY-POSTURE.md")
        self.assertEqual(self.posture["doc"], "SOM-DOC-11073")
        self.assertTrue(os.path.isfile(DOC))
        with open(DOC) as f:
            head = f.read(400)
        self.assertIn("SOM-DOC-11073", head)

    def test_upstream_pin(self):
        up = self.posture["upstream"]
        self.assertEqual(up["repo"], "kindlingai/tessera")
        self.assertEqual(up["pin"], "v0.4.20")
        self.assertEqual(up["commit"], PIN_COMMIT)

    def test_bind_matches_the_serve_guard(self):
        with open(os.path.join(BIN, "tessera-serve")) as f:
            guard = f.read()
        m = re.search(r"tesserax .*serve\s+--host\s+(\S+)", guard)
        self.assertIsNotNone(m, "no serve launch line found")
        self.assertEqual(self.posture["bind"]["host"], m.group(1))
        self.assertEqual(self.posture["bind"]["host"], "127.0.0.1")
        # The port is the discovered one (the fixture's port file).
        self.assertEqual(self.posture["bind"]["port"], 44337)

    def test_serve_user_is_live(self):
        self.assertEqual(self.posture["serveUser"], getpass.getuser())

    def test_default_model_provenance(self):
        model = self.posture["defaultModel"]
        self.assertEqual(model["recipe"], "qwen3-0.6b")
        self.assertEqual(model["weights"], WEIGHTS)
        self.assertEqual(model["format"], "safetensors")

    def test_egress_is_the_audited_three(self):
        endpoints = [e["endpoint"] for e in self.posture["egress"]]
        self.assertEqual(endpoints, [
            "huggingface.co",
            "tessera.kindlingai.dev/catalog.json",
            "tessera.kindlingai.dev/install",
        ])
        for entry in self.posture["egress"]:
            for key in ("when", "payload", "fleetDefault"):
                self.assertTrue(entry[key], entry)

    def test_verdict_strings_present(self):
        self.assertIn("none found", self.posture["telemetry"])
        self.assertIn("executes nothing",
                      self.posture["toolExecution"])


if __name__ == "__main__":
    unittest.main()
