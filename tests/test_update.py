#!/usr/bin/env python3
# Update contract (SOM-DOC-11016) — stdlib-only QA suite.
#
# Run from the tessera-panel directory:
#   python3 -m unittest discover -s tests -v
#
# Black-box: drives bin/tessera-update-check against fixture plugin
# dirs with file:// source overrides and a fake tesserax, and
# bin/plugin-update against a fake `omarchy` CLI. No network: every
# URL the check would fetch is a local file or a deliberate miss.
#
# The classification cases pin the contract's four states —
# current / available / ahead / unknown — including the regression
# that motivated the contract: a local build AHEAD of the published
# version must not read as "update available" (the old checker
# compared with string !=).

import json
import os
import subprocess
import tempfile
import unittest
from pathlib import Path

PANEL = Path(__file__).resolve().parent.parent
CHECK_SRC = PANEL / "bin" / "tessera-update-check"
APPLY_SRC = PANEL / "bin" / "plugin-update"


def write(path, text, mode=0o644):
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(text)
    path.chmod(mode)


class CheckCase(unittest.TestCase):
    def setUp(self):
        self.tmp = Path(tempfile.mkdtemp(prefix="tessera-update-check-"))
        self.plugin = self.tmp / "plugin"
        write(self.plugin / "bin" / "tessera-update-check",
              CHECK_SRC.read_text(), 0o755)
        self.upstream = self.tmp / "upstream-manifest.json"
        self.release = self.tmp / "release.json"
        self.fakebin = self.tmp / "fakebin"
        write(self.fakebin / "tesserax",
              "#!/bin/bash\necho 'tesserax 0.4.15'\n", 0o755)

    def run_check(self, installed="0.12.0", upstream="0.12.0",
                  tag="v0.4.15", raw_url=None, api_url=None):
        write(self.plugin / "manifest.json",
              json.dumps({"id": "somacomarchy.tessera",
                          "version": installed}))
        write(self.upstream, json.dumps({"version": upstream}))
        write(self.release, json.dumps({"tag_name": tag}))
        env = dict(os.environ)
        env["PATH"] = str(self.fakebin) + os.pathsep + env["PATH"]
        env["TESSERA_PLUGIN_RAW_URL"] = raw_url or ("file://" + str(self.upstream))
        env["TESSERA_API_URL"] = api_url or ("file://" + str(self.release))
        env["TESSERA_ATOM_URL"] = "file:///nonexistent-atom-feed"
        out = subprocess.run(
            [str(self.plugin / "bin" / "tessera-update-check")],
            capture_output=True, text=True, env=env, timeout=60)
        self.assertEqual(out.returncode, 0, out.stderr)
        return json.loads(out.stdout)

    def test_current(self):
        r = self.run_check(installed="0.12.0", upstream="0.12.0")
        self.assertEqual(r["plugin"]["state"], "current")
        self.assertFalse(r["plugin"]["updateAvailable"])
        self.assertEqual(r["plugin"]["source"], "manifest")
        comp = {c["name"]: c for c in r["components"]}
        self.assertEqual(comp["plugin"]["state"], "current")
        self.assertEqual(comp["plugin"]["upstream"]["graded"], "primary")

    def test_available(self):
        r = self.run_check(installed="0.11.0", upstream="0.12.0")
        self.assertEqual(r["plugin"]["state"], "available")
        self.assertTrue(r["plugin"]["updateAvailable"])
        self.assertEqual(r["state"], "available")

    def test_ahead_is_not_an_update_offer(self):
        # The contract regression: string != flagged this as an
        # update. A local build ahead of published is a fact, not
        # an offer.
        r = self.run_check(installed="0.12.0", upstream="0.11.0")
        self.assertEqual(r["plugin"]["state"], "ahead")
        self.assertFalse(r["plugin"]["updateAvailable"])

    def test_unknown_offline_has_reason(self):
        r = self.run_check(raw_url="file:///nonexistent-manifest",
                           api_url="file:///nonexistent-release")
        self.assertEqual(r["plugin"]["state"], "unknown")
        self.assertTrue(r["plugin"]["reason"])
        self.assertFalse(r["plugin"]["checked"])
        self.assertFalse(r["plugin"]["updateAvailable"])
        self.assertEqual(r["tessera"]["state"], "unknown")
        self.assertTrue(r["tessera"]["reason"])

    def test_tessera_available_and_ahead(self):
        r = self.run_check(tag="v0.4.20")
        self.assertEqual(r["tessera"]["state"], "available")
        self.assertTrue(r["tessera"]["updateAvailable"])
        r = self.run_check(tag="v0.4.9")
        self.assertEqual(r["tessera"]["state"], "ahead")
        self.assertFalse(r["tessera"]["updateAvailable"])

    def _git_fixture(self):
        repo = self.plugin
        subprocess.run(["git", "init", "-q", "-b", "master", str(repo)],
                       check=True)
        write(repo / "manifest.json",
              json.dumps({"id": "somacomarchy.tessera",
                          "version": "0.12.0"}))
        subprocess.run(["git", "-C", str(repo), "add", "-A"], check=True)
        subprocess.run(["git", "-C", str(repo), "-c", "user.email=t@t",
                        "-c", "user.name=t", "commit", "-qm", "one"],
                       check=True)
        bare = self.tmp / "remote.git"
        subprocess.run(["git", "init", "-q", "--bare", "-b", "master",
                        str(bare)], check=True)
        subprocess.run(["git", "-C", str(repo), "remote", "add",
                        "origin", str(bare)], check=True)
        subprocess.run(["git", "-C", str(repo), "push", "-q", "origin",
                        "master"], check=True)
        return repo, bare

    def test_lsremote_fallback_current(self):
        self._git_fixture()
        r = self.run_check(raw_url="file:///nonexistent-manifest")
        self.assertEqual(r["plugin"]["source"], "ls-remote")
        self.assertEqual(r["plugin"]["state"], "current")
        comp = {c["name"]: c for c in r["components"]}
        self.assertEqual(comp["plugin"]["upstream"]["graded"], "fallback")

    def test_lsremote_fallback_unorderable_pins_are_unknown(self):
        repo, bare = self._git_fixture()
        # Advance the remote from a second clone; the fixture
        # checkout has never fetched the new object, so ancestry
        # cannot be checked and the honest state is unknown.
        other = self.tmp / "other"
        subprocess.run(["git", "clone", "-q", str(bare), str(other)],
                       check=True)
        write(other / "manifest.json",
              json.dumps({"id": "somacomarchy.tessera",
                          "version": "0.13.0"}))
        subprocess.run(["git", "-C", str(other), "add", "-A"], check=True)
        subprocess.run(["git", "-C", str(other), "-c", "user.email=t@t",
                        "-c", "user.name=t", "commit", "-qm", "two"],
                       check=True)
        subprocess.run(["git", "-C", str(other), "push", "-q", "origin",
                        "master"], check=True)
        r = self.run_check(raw_url="file:///nonexistent-manifest")
        self.assertEqual(r["plugin"]["source"], "ls-remote")
        self.assertEqual(r["plugin"]["state"], "unknown")
        self.assertIn("ancestry", r["plugin"]["reason"])
        self.assertFalse(r["plugin"]["updateAvailable"])


FAKE_OMARCHY = """#!/bin/bash
# Fake omarchy CLI for plugin-update dry paths. Mode via FAKE_MODE:
#   bump    plugin update rewrites the installed manifest to 0.12.0
#   noop    plugin update succeeds, changes nothing
#   carryin plugin update fails; remove + add lands 0.12.0
#   fail    everything fails
echo "omarchy $*" >> "$FAKE_LOG"
dir="$FAKE_PLUGIN_DIR"
case "$1 $2" in
  "plugin update")
    if [[ $FAKE_MODE == "bump" ]]; then
      python3 -c "import json;p='$dir/manifest.json';d=json.load(open(p));d['version']='0.12.0';json.dump(d,open(p,'w'))"
      exit 0
    fi
    [[ $FAKE_MODE == "noop" ]] && exit 0
    exit 1 ;;
  "plugin remove") exit 0 ;;
  "plugin add")
    if [[ $FAKE_MODE == "carryin" ]]; then
      python3 -c "import json;p='$dir/manifest.json';d=json.load(open(p));d['version']='0.12.0';json.dump(d,open(p,'w'))"
      exit 0
    fi
    exit 1 ;;
  "restart shell") exit 0 ;;
esac
exit 0
"""


class ApplyCase(unittest.TestCase):
    def setUp(self):
        self.tmp = Path(tempfile.mkdtemp(prefix="tessera-plugin-update-"))
        self.home = self.tmp / "home"
        self.config = self.tmp / "config"
        self.state_home = self.tmp / "state"
        self.installed = (self.config / "omarchy" / "plugins"
                          / "somacomarchy.tessera")
        write(self.installed / "bin" / "plugin-update",
              APPLY_SRC.read_text(), 0o755)
        write(self.installed / "manifest.json",
              json.dumps({"id": "somacomarchy.tessera",
                          "version": "0.11.0"}))
        self.fakebin = self.tmp / "fakebin"
        self.fake_log = self.tmp / "omarchy.log"
        write(self.fakebin / "omarchy", FAKE_OMARCHY, 0o755)

    def run_apply(self, mode):
        env = dict(os.environ)
        env.update({
            "HOME": str(self.home),
            "XDG_CONFIG_HOME": str(self.config),
            "XDG_STATE_HOME": str(self.state_home),
            "PATH": str(self.fakebin) + os.pathsep + "/usr/bin:/bin",
            "FAKE_MODE": mode,
            "FAKE_LOG": str(self.fake_log),
            "FAKE_PLUGIN_DIR": str(self.installed),
        })
        out = subprocess.run([str(self.installed / "bin" / "plugin-update")],
                             capture_output=True, text=True, env=env,
                             timeout=120)
        self.assertEqual(out.returncode, 0, out.stderr)
        return out.stdout

    def verdict_of(self, stdout):
        lines = [l for l in stdout.splitlines() if l.startswith("verdict:")]
        self.assertEqual(len(lines), 1, stdout)
        self.assertEqual(stdout.strip().splitlines()[-1], lines[0])
        return lines[0]

    def test_updated_with_snapshot_outside_plugins(self):
        out = self.run_apply("bump")
        self.assertEqual(self.verdict_of(out),
                         "verdict: updated plugin 0.11.0 -> 0.12.0")
        backups = list((self.state_home / "omarchy" / "tessera"
                        / "backups").iterdir())
        self.assertEqual(len(backups), 1)
        self.assertEqual(
            json.loads((backups[0] / "manifest.json").read_text())["version"],
            "0.11.0")
        # And nothing backup-shaped landed inside the plugins dir.
        siblings = [p.name for p in self.installed.parent.iterdir()]
        self.assertEqual(siblings, ["somacomarchy.tessera"])

    def test_already_current(self):
        out = self.run_apply("noop")
        self.assertEqual(self.verdict_of(out),
                         "verdict: already current (0.11.0)")

    def test_carryin_fallback(self):
        out = self.run_apply("carryin")
        v = self.verdict_of(out)
        self.assertTrue(v.startswith("verdict: updated plugin 0.11.0 -> 0.12.0"),
                        v)
        self.assertIn("remove + re-add", v)

    def test_failed_at_fetch(self):
        out = self.run_apply("fail")
        v = self.verdict_of(out)
        self.assertTrue(v.startswith("verdict: failed at step fetch"), v)


if __name__ == "__main__":
    unittest.main()
