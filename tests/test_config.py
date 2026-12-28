"""Config file parsing: load_config must never execute values, save_config must
round-trip them, and every key the CLI saves must be on the CONFIG_KEYS allowlist.

Run with: python3 -m unittest discover -s tests
"""

import os
from pathlib import Path
import re
import subprocess
import tempfile
import unittest


ROOT = Path(__file__).resolve().parents[1]
UTILS = ROOT / "lib" / "utils.sh"

# Values that would run code or break quoting if the config were sourced or
# written unquoted. MARKER is replaced with a per-test file path; if any payload
# runs, that file appears.
TRICKY_VALUES = [
    "$(touch MARKER)",
    "`touch MARKER`",
    "x; touch MARKER",
    "it's quoted",
    "'; touch MARKER; '",
    '"; touch MARKER; "',
    "back\\slash \\' and \\\"",
    "$HOME and ${PATH}",
    "a=b=c",
    "  padded  ",
    "ghp_abc123|&><*?[]{}!#~",
]


class ConfigTest(unittest.TestCase):
    def run_bash(self, script, home):
        """Source lib/utils.sh with a throwaway HOME and run script after it."""
        result = subprocess.run(
            ["/bin/bash", "-c", 'set -e\nsource "$UTILS"\n' + script],
            env={"PATH": os.environ["PATH"], "HOME": home, "UTILS": str(UTILS)},
            capture_output=True, text=True, timeout=20,
        )
        self.assertEqual(result.returncode, 0, result.stderr)
        return result.stdout

    def test_tricky_values_round_trip_and_never_run(self):
        for raw in TRICKY_VALUES:
            with self.subTest(value=raw), tempfile.TemporaryDirectory() as home:
                marker = os.path.join(home, "pwned")
                value = raw.replace("MARKER", marker)
                result = subprocess.run(
                    ["/bin/bash", "-c",
                     'set -e\nsource "$UTILS"\n'
                     'save_config MAC_DOMAIN "$VALUE"\n'
                     'unset MAC_DOMAIN\n'
                     'load_config\n'
                     'printf "%s" "$MAC_DOMAIN"\n'],
                    env={"PATH": os.environ["PATH"], "HOME": home,
                         "UTILS": str(UTILS), "VALUE": value},
                    capture_output=True, text=True, timeout=20,
                )
                self.assertEqual(result.returncode, 0, result.stderr)
                self.assertEqual(result.stdout, value)
                self.assertFalse(os.path.exists(marker), "a config value was executed")

                # Older releases `source` the file. The saved form must stay inert there too.
                sourced = subprocess.run(
                    ["/bin/bash", "-c", 'source "$HOME/.trustarc-cli-config"\nprintf "%s" "$MAC_DOMAIN"'],
                    env={"PATH": os.environ["PATH"], "HOME": home},
                    capture_output=True, text=True, timeout=20,
                )
                self.assertEqual(sourced.returncode, 0, sourced.stderr)
                self.assertEqual(sourced.stdout, value)
                self.assertFalse(os.path.exists(marker), "sourcing the saved file executed a value")

    def test_legacy_formats_still_load(self):
        with tempfile.TemporaryDirectory() as home:
            Path(home, ".trustarc-cli-config").write_text(
                "# a comment\n"
                "MAC_DOMAIN=legacy_unquoted.com\n"
                'WEBSITE="https://double.example"\n'
                "export LAST_PLATFORM=ios\n"
                "SDK_STREAM='stable'\r\n"
                "   TRUSTARC_TOKEN=tok_123   \n"
                "not a config line\n"
            )
            out = self.run_bash(
                'load_config\n'
                'printf "%s|%s|%s|%s|%s" "$MAC_DOMAIN" "$WEBSITE" "$LAST_PLATFORM" "$SDK_STREAM" "$TRUSTARC_TOKEN"\n',
                home,
            )
            self.assertEqual(out, "legacy_unquoted.com|https://double.example|ios|stable|tok_123")

    def test_unknown_keys_are_ignored(self):
        with tempfile.TemporaryDirectory() as home:
            marker = os.path.join(home, "pwned")
            Path(home, ".trustarc-cli-config").write_text(
                f"PATH=/nowhere\nIFS=x\nload_config=oops\nEVIL=$(touch {marker})\nMAC_DOMAIN=ok.com\n"
            )
            out = self.run_bash('load_config\nprintf "%s|%s" "$PATH" "$MAC_DOMAIN"\n', home)
            self.assertEqual(out, os.environ["PATH"] + "|ok.com")
            self.assertFalse(os.path.exists(marker))

    def test_save_rejects_unknown_key_and_keeps_file_private(self):
        with tempfile.TemporaryDirectory() as home:
            result = subprocess.run(
                ["/bin/bash", "-c", 'source "$UTILS"\nsave_config PATH /tmp'],
                env={"PATH": os.environ["PATH"], "HOME": home, "UTILS": str(UTILS)},
                capture_output=True, text=True, timeout=20,
            )
            self.assertNotEqual(result.returncode, 0)
            self.assertFalse(Path(home, ".trustarc-cli-config").exists())

            self.run_bash('save_config TRUSTARC_TOKEN secret\n', home)
            mode = Path(home, ".trustarc-cli-config").stat().st_mode & 0o777
            self.assertEqual(mode, 0o600)

    def test_save_removes_legacy_backup(self):
        with tempfile.TemporaryDirectory() as home:
            bak = Path(home, ".trustarc-cli-config.bak")
            bak.write_text("TRUSTARC_TOKEN=old_token\n")
            self.run_bash('save_config MAC_DOMAIN x.com\n', home)
            self.assertFalse(bak.exists(), "old .bak with the token was left behind")

    def test_every_saved_key_is_allowed(self):
        # The installer runs with set -e, so a save_config key missing from
        # CONFIG_KEYS would stop it mid-run.
        allowed = set(
            re.search(r'CONFIG_KEYS="([^"]*)"', UTILS.read_text(), re.S)
            .group(1).replace("\\\n", " ").split()
        )
        used = set()
        for path in (ROOT / "lib").glob("*.sh"):
            for line in path.read_text().splitlines():
                if line.lstrip().startswith("#"):
                    continue
                # Calls look like: save_config "KEY" "$value"
                for match in re.finditer(r'\bsave_config\s+"([A-Za-z_][A-Za-z0-9_]*)"', line):
                    used.add(match.group(1))
        # Calls that pass the key some other way (unquoted or via a variable) would
        # be missed above, so make sure we found every call site.
        calls = sum(
            len(re.findall(r'^\s*save_config\s', p.read_text(), re.M))
            for p in (ROOT / "lib").glob("*.sh")
        )
        quoted = sum(
            len(re.findall(r'^\s*save_config\s+"[A-Za-z_][A-Za-z0-9_]*"', p.read_text(), re.M))
            for p in (ROOT / "lib").glob("*.sh")
        )
        self.assertEqual(calls, quoted, "a save_config call doesn't pass a quoted literal key")
        self.assertTrue(used, "found no save_config calls")
        self.assertEqual(used - allowed, set(), "save_config keys missing from CONFIG_KEYS")


if __name__ == "__main__":
    unittest.main()
