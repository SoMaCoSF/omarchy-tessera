#!/usr/bin/env python3
# Billing traces (SOM-DOC-10983) — stdlib-only QA suite.
#
# Run from the tessera-panel directory:
#   python3 -m unittest discover -s tests -v
#
# Black-box like the plugin's other exercises: every test drives
# bin/tessera-perf as a CLI against a throwaway XDG_STATE_HOME, plus
# one white-box check that the no-substrate fallback mint is
# byte-identical to the substrate's own mint. No network, no server.

import hashlib
import importlib.machinery
import importlib.util
import json
import os
import sqlite3
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

PANEL = Path(__file__).resolve().parent.parent
PERF = PANEL / "bin" / "tessera-perf"
SUBSTRATE_DIR = Path.home() / "workspace" / "substrate"
PROMPT = "What is the secret word ZEBRA?"


def load_perf_module(substrate_dir):
    """Import bin/tessera-perf as a module with a chosen substrate
    dir, for the mint-parity check."""
    env_key = "TESSERA_SUBSTRATE_DIR"
    old = os.environ.get(env_key)
    os.environ[env_key] = str(substrate_dir)
    try:
        loader = importlib.machinery.SourceFileLoader("tessera_perf",
                                                      str(PERF))
        spec = importlib.util.spec_from_loader("tessera_perf", loader)
        mod = importlib.util.module_from_spec(spec)
        loader.exec_module(mod)
        return mod
    finally:
        if old is None:
            os.environ.pop(env_key, None)
        else:
            os.environ[env_key] = old


class TraceCliCase(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.mkdtemp(prefix="tessera-traces-")
        self.env = dict(os.environ, XDG_STATE_HOME=self.tmp)
        self.state = Path(self.tmp) / "omarchy" / "tessera"
        self.jsonl = self.state / "traces.jsonl"
        self.db_path = self.state / "perf.db"

    def run_perf(self, *argv, stdin=b"", env_extra=None):
        env = dict(self.env)
        if env_extra:
            env.update(env_extra)
        return subprocess.run(
            [sys.executable, str(PERF), *argv], input=stdin,
            capture_output=True, env=env, timeout=60)

    def commit(self, payload=PROMPT, **kw):
        argv = ["trace-commit", "--kind", kw.get("kind", "ask"),
                "--surface", kw.get("surface", "tessera"),
                "--payload-stdin", "--mark-started"]
        if kw.get("build"):
            argv += ["--build", kw["build"]]
        if kw.get("model"):
            argv += ["--model", kw["model"]]
        proc = self.run_perf(*argv, stdin=payload.encode())
        self.assertEqual(proc.returncode, 0, proc.stderr.decode())
        return proc.stdout.decode().strip()

    def close(self, trace_uuid, *extra):
        proc = self.run_perf("trace-close", "--uuid", trace_uuid,
                             *extra)
        return proc

    def records(self):
        return [json.loads(ln) for ln in
                self.jsonl.read_text().splitlines() if ln.strip()]

    def db_rows(self, record=None):
        db = sqlite3.connect(self.db_path)
        db.row_factory = sqlite3.Row
        sql = "SELECT * FROM traces"
        if record:
            rows = db.execute(sql + " WHERE record = ?",
                              (record,)).fetchall()
        else:
            rows = db.execute(sql).fetchall()
        db.close()
        return rows


class TestCommit(TraceCliCase):
    def test_mint_creates_commit_record(self):
        tid = self.commit(build="0.4.15", model="stub-model-1")
        recs = self.records()
        self.assertEqual(len(recs), 1)
        rec = recs[0]
        self.assertEqual(rec["record"], "commit")
        self.assertEqual(rec["uuid"], tid)
        self.assertEqual(rec["kind"], "ask")
        self.assertEqual(rec["surface"], "tessera")
        self.assertEqual(rec["lane"], "trace")
        self.assertTrue(rec["provisional"])
        self.assertIsNotNone(rec["submitted_at"])
        self.assertEqual(rec["started_at"], rec["submitted_at"])
        self.assertIsNone(rec["closed_at"])
        self.assertEqual(
            rec["input_hash"],
            hashlib.sha256(PROMPT.encode()).hexdigest())
        self.assertEqual(rec["input_chars"], len(PROMPT))
        self.assertEqual(rec["input_summary"],
                         f"ask submission, {len(PROMPT)} chars")
        self.assertEqual(rec["prev"], "GENESIS")
        self.assertEqual(rec["prev_hash"], "GENESIS")
        self.assertEqual(len(rec["hash"]), 64)
        # The DB carries the same record, joined to the perf DB's
        # own dimension keys.
        rows = self.db_rows("commit")
        self.assertEqual(len(rows), 1)
        self.assertEqual(rows[0]["trace_uuid"], tid)
        self.assertEqual(rows[0]["hash"], rec["hash"])
        self.assertIsNotNone(rows[0]["build_id"])
        self.assertIsNotNone(rows[0]["model_id"])
        self.assertIsNotNone(rows[0]["machine_id"])

    def test_trace_uuid_decodes_as_trace_lane(self):
        if not (SUBSTRATE_DIR / "substrate.py").exists():
            self.skipTest("substrate checkout absent on this machine")
        sys.path.insert(0, str(SUBSTRATE_DIR))
        import substrate as S
        tid = self.commit()
        dec = S.decode(tid)
        self.assertEqual(dec["type"], 0x521)
        self.assertEqual(dec["ns"], S.fnv1a12("trace:tessera"))
        self.assertEqual(dec["ver"], 8)
        self.assertEqual(dec["domain"], 2)  # kind code: ask
        self.assertEqual(dec["prov"], 0x3)

    def test_identical_prompts_mint_distinct_traces(self):
        a = self.commit()
        b = self.commit()
        self.assertNotEqual(a, b)


class TestClose(TraceCliCase):
    def test_close_appends_outcome_and_never_edits_commit(self):
        tid = self.commit()
        before = self.jsonl.read_bytes()
        proc = self.close(tid, "--outcome", "ok", "--wall-ms", "250",
                          "--tokens-in", "9", "--tokens-out", "4",
                          "--cost-grade", "measured")
        self.assertEqual(proc.returncode, 0, proc.stderr.decode())
        after = self.jsonl.read_bytes()
        self.assertTrue(after.startswith(before))  # append-only
        recs = self.records()
        self.assertEqual(len(recs), 2)
        out = recs[1]
        self.assertEqual(out["record"], "outcome")
        self.assertEqual(out["uuid"], tid)
        self.assertEqual(out["outcome"], "ok")
        self.assertIsNone(out["failure_mode"])
        self.assertEqual(out["wall_ms"], 250)
        self.assertEqual(out["tokens_in"], 9)
        self.assertEqual(out["tokens_out"], 4)
        self.assertIsNone(out["monetary"])  # no real price -> null
        self.assertIsNone(out["currency"])
        self.assertIsNotNone(out["closed_at"])
        rows = self.db_rows("outcome")
        self.assertEqual(len(rows), 1)
        self.assertEqual(rows[0]["outcome"], "ok")
        self.assertEqual(rows[0]["wall_ms"], 250)

    def test_failed_run_closes_with_failure_mode(self):
        tid = self.commit(kind="serve")
        proc = self.close(tid, "--outcome", "failed",
                          "--failure-mode",
                          "server exited before its ready line",
                          "--wall-ms", "180000")
        self.assertEqual(proc.returncode, 0, proc.stderr.decode())
        out = self.records()[1]
        self.assertEqual(out["outcome"], "failed")
        self.assertEqual(out["failure_mode"],
                         "server exited before its ready line")
        self.assertEqual(out["wall_ms"], 180000)
        rows = self.db_rows("outcome")
        self.assertEqual(rows[0]["failure_mode"],
                         "server exited before its ready line")

    def test_non_ok_close_requires_failure_mode(self):
        tid = self.commit()
        proc = self.close(tid, "--outcome", "timeout",
                          "--wall-ms", "600000")
        self.assertEqual(proc.returncode, 2)
        self.assertEqual(len(self.records()), 1)  # nothing appended

    def test_monetary_requires_currency_and_vice_versa_null(self):
        tid = self.commit()
        proc = self.close(tid, "--outcome", "ok", "--wall-ms", "10",
                          "--monetary", "0.01")
        self.assertEqual(proc.returncode, 2)
        proc = self.close(tid, "--outcome", "ok", "--wall-ms", "10",
                          "--monetary", "0.01", "--currency", "USD",
                          "--cost-grade", "measured")
        self.assertEqual(proc.returncode, 0, proc.stderr.decode())
        out = self.records()[1]
        self.assertEqual(out["monetary"], 0.01)
        self.assertEqual(out["currency"], "USD")

    def test_double_close_refused(self):
        tid = self.commit()
        self.assertEqual(self.close(
            tid, "--outcome", "ok", "--wall-ms", "1").returncode, 0)
        proc = self.close(tid, "--outcome", "ok", "--wall-ms", "1")
        self.assertEqual(proc.returncode, 1)
        self.assertEqual(len(self.records()), 2)

    def test_close_without_commit_refused(self):
        proc = self.close("5216a60e-0000-8000-8000-000000000000",
                          "--outcome", "ok", "--wall-ms", "1")
        self.assertEqual(proc.returncode, 1)
        self.assertFalse(self.jsonl.exists())


class TestChain(TraceCliCase):
    def test_jsonl_chain_verifies(self):
        a = self.commit()
        self.close(a, "--outcome", "ok", "--wall-ms", "5")
        b = self.commit(payload="second prompt")
        self.close(b, "--outcome", "failed", "--failure-mode",
                   "server answered HTTP 500", "--wall-ms", "7")
        proc = self.run_perf("trace-verify")
        self.assertEqual(proc.returncode, 0, proc.stdout.decode())
        self.assertIn("CHAIN 4 pass / 0 fail", proc.stdout.decode())
        self.assertIn("HASH 4 pass / 0 fail", proc.stdout.decode())
        # And with the substrate's own verifier, when present.
        if (SUBSTRATE_DIR / "substrate.py").exists():
            sys.path.insert(0, str(SUBSTRATE_DIR))
            import substrate as S
            lines = S.read_lines(str(self.jsonl))
            counts, failures = S.verify_chain_lines(lines)
            self.assertEqual(failures, [])
            self.assertEqual(counts, {"CHAIN": [4, 0], "HASH": [4, 0]})

    def test_tampered_chain_fails_verify(self):
        tid = self.commit()
        self.close(tid, "--outcome", "ok", "--wall-ms", "5")
        lines = self.jsonl.read_text().splitlines()
        rec = json.loads(lines[0])
        rec["input_chars"] = 999999  # edit history: must not verify
        lines[0] = json.dumps(rec, sort_keys=True,
                              separators=(",", ":"))
        self.jsonl.write_text("\n".join(lines) + "\n")
        proc = self.run_perf("trace-verify")
        self.assertEqual(proc.returncode, 1)


class TestPrivacy(TraceCliCase):
    def test_no_content_or_identifiers_in_traces(self):
        tid = self.commit()
        self.close(tid, "--outcome", "ok", "--wall-ms", "5")
        blob = self.jsonl.read_text()
        self.assertNotIn("ZEBRA", blob)
        self.assertNotIn("secret word", blob)
        db = sqlite3.connect(self.db_path)
        summaries = [r[0] for r in db.execute(
            "SELECT input_summary FROM traces").fetchall()]
        db.close()
        for s in summaries:
            if s is not None:
                self.assertNotIn("ZEBRA", s)


class TestFallbackMint(unittest.TestCase):
    def test_mirror_mint_matches_substrate_mint(self):
        if not (SUBSTRATE_DIR / "substrate.py").exists():
            self.skipTest("substrate checkout absent on this machine")
        mod = load_perf_module("/nonexistent-substrate-dir")
        self.assertIsNone(mod._load_substrate())
        lane = mod.trace_lane("tessera")
        content = {"kind": "ask", "surface": "tessera",
                   "submitted_at": "2026-12-01T00:00:00Z",
                   "input_hash": "ab" * 32, "seq": 3}
        mirror = mod._mint_mirror(lane, 1764547200, 2 << 4, content)
        sys.path.insert(0, str(SUBSTRATE_DIR))
        import substrate as S
        real = S.mint(lane, ts_field=1764547200, fractal=2 << 4,
                      content=content)
        self.assertEqual(mirror, real)



class TestFallbackCli(TraceCliCase):
    def test_commit_works_without_substrate_checkout(self):
        proc = self.run_perf(
            "trace-commit", "--kind", "probe", "--payload-stdin",
            stdin=b"probe payload",
            env_extra={"TESSERA_SUBSTRATE_DIR": "/nonexistent"})
        self.assertEqual(proc.returncode, 0, proc.stderr.decode())
        tid = proc.stdout.decode().strip()
        self.assertTrue(tid.startswith("521"))
        proc = self.run_perf("trace-verify", env_extra={
            "TESSERA_SUBSTRATE_DIR": "/nonexistent"})
        self.assertEqual(proc.returncode, 0, proc.stdout.decode())


class TestPerfRegression(TraceCliCase):
    def test_record_serve_ask_compare_still_work(self):
        proc = self.run_perf("record-serve", "--model", "m1",
                             "--backend", "cpu", "--ready-s", "2.5",
                             "--build", "0.4.15")
        self.assertEqual(proc.returncode, 0, proc.stderr.decode())
        proc = self.run_perf("record-ask", "--model", "m1",
                             "--latency-s", "1.5", "--ok",
                             "--build", "0.4.15", "--prompt-chars", "10",
                             "--completion-tokens", "3")
        self.assertEqual(proc.returncode, 0, proc.stderr.decode())
        proc = self.run_perf("compare")
        self.assertEqual(proc.returncode, 0, proc.stderr.decode())
        self.assertIn("0.4.15", proc.stdout.decode())
        proc = self.run_perf("init")
        self.assertIn("traces=0", proc.stdout.decode())


if __name__ == "__main__":
    unittest.main()
