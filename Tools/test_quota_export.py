import json
from datetime import datetime, timedelta, timezone
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest
from unittest.mock import patch

from quota_export import antigravity_rows, codex_rows, read_codex, write_snapshot

NOW = datetime(2026, 12, 1, 0, tzinfo=timezone.utc)


class QuotaTests(unittest.TestCase):
    def test_codex_all_buckets_take_precedence_over_legacy(self):
        row = {"primary": {"usedPercent": 0, "windowDurationMins": 300, "resetsAt": 1800000000},
               "secondary": {"usedPercent": 100, "windowDurationMins": 10080}}
        values = codex_rows({"rateLimitsByLimitId": {"a": row, "b": row}, "rateLimits": row})
        self.assertEqual([v["usedPercent"] for v in values], [0, 100, 0, 100])
        self.assertEqual(len({v["window"] for v in values}), 4)
        self.assertIn("resetsAt", values[0])

    def test_codex_legacy_and_invalid_window(self):
        values = codex_rows({"rateLimits": {"primary": {"usedPercent": 101}, "secondary": {"usedPercent": 32}}})
        self.assertEqual(values, [dict(platform="Codex", window="codex · secondary", usedPercent=32)])

    def test_antigravity_fraction_amount_and_unavailable(self):
        values = antigravity_rows({"quota": {"weekly": {"remaining_fraction": .9378},
                                              "credit": {"remaining_amount": 0, "reset_in_seconds": 60},
                                              "off": {"disabled": True, "remaining_fraction": 1},
                                              "unknown": {}}}, NOW)
        self.assertEqual(values[0]["usedPercent"], 6.22)
        self.assertEqual(values[1]["remainingAmount"], 0)
        self.assertEqual(values[1]["resetsAt"], "2026-12-01T00:01:00Z")
        self.assertEqual(len(values), 2)

    def test_missing_quota_is_not_account_usage(self):
        with self.assertRaises(ValueError):
            antigravity_rows({"context_window": {"used_percentage": 42}}, NOW)

    def test_atomic_merge_preserves_measurement_times_and_removes_retired_windows(self):
        with tempfile.TemporaryDirectory() as tmp:
            path = Path(tmp) / "quota.json"
            write_snapshot(path, "Codex", codex_rows({"rateLimits": {"primary": {"usedPercent": 25}}}), NOW)
            rows = antigravity_rows({"quota": {"weekly": {"remaining_fraction": 0}}}, NOW)
            write_snapshot(path, "Antigravity", rows, NOW + timedelta(hours=1))
            data = json.loads(path.read_text(encoding="utf-8"))
            self.assertEqual(len(data["quotas"]), 2)
            self.assertEqual(data["quotas"][1]["measuredAt"], "2026-12-01T00:00:00Z")
            write_snapshot(path, "Antigravity", [], NOW + timedelta(hours=2))
            self.assertEqual([r["platform"] for r in json.loads(path.read_text(encoding="utf-8"))["quotas"]], ["Codex"])

    def test_cli_does_not_copy_unrelated_status_fields(self):
        with tempfile.TemporaryDirectory() as tmp:
            path = Path(tmp) / "snapshot.json"
            script = Path(__file__).with_name("quota_export.py")
            subprocess.run([sys.executable, script, "antigravity", "--out", path],
                           input=json.dumps({"email": "private@example.org", "workspace": {"current_dir": "private"},
                                             "quota": {"5h": {"remaining_fraction": .8}}}),
                           text=True, capture_output=True, check=True)
            raw = path.read_text(encoding="utf-8")
            self.assertNotIn("private", raw)
            self.assertEqual(json.loads(raw)["quotas"][0]["usedPercent"], 20)

    def test_codex_stdio_handshake_and_notifications(self):
        # Exercise the same subprocess, line protocol and timeout reader as the CLI.
        server = """
import sys, json
def read(): return json.loads(sys.stdin.readline())
def send(message): print(json.dumps(message), flush=True)
m=read()
assert m['method']=='initialize'
send(dict(id=m['id'],result={}))
assert read()['method']=='initialized'
m=read()
assert m['method']=='account/rateLimits/read'
send(dict(method='notification',params={}))
send(dict(id=m['id'],result=dict(rateLimits=dict(primary=dict(usedPercent=17)))))
sys.stdin.read()
"""
        original = subprocess.Popen
        def start_mock(_command, **kwargs):
            return original([sys.executable, "-u", "-c", server], **kwargs)
        with patch("quota_export.subprocess.Popen", start_mock):
            self.assertEqual(codex_rows(read_codex(sys.executable))[0]["usedPercent"], 17)


if __name__ == "__main__":
    unittest.main()
