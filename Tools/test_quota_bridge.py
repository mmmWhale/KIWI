from datetime import datetime, timezone
from http.client import HTTPSConnection
import json
from pathlib import Path
import secrets
import ssl
import subprocess
import sys
import tempfile
import threading
import unittest
from unittest.mock import patch

from cryptography.hazmat.primitives.serialization import Encoding

from quota_bridge import QuotaServer, RESOURCE, identity, lan_host, wire_snapshot
from quota_export import claude_rows, read_codex, write_snapshot


class LocalTestServer(QuotaServer):
    def verify_request(self, request, client_address):
        return client_address[0] == "127.0.0.1"


class BridgeChecks(unittest.TestCase):
    def setUp(self):
        self.folder = tempfile.TemporaryDirectory()
        self.addCleanup(self.folder.cleanup)
        self.path = Path(self.folder.name) / "quota.json"
        self.now = datetime.now(timezone.utc)
        tls, certificate = identity("127.0.0.1")
        self.client = ssl.create_default_context(cadata=certificate.public_bytes(Encoding.PEM).decode())
        self.client.minimum_version = ssl.TLSVersion.TLSv1_3
        self.code = secrets.token_urlsafe(32)
        self._token = None
        self.server = LocalTestServer(("127.0.0.1", 0), tls, self.code, self.path)
        self.addCleanup(self.server.server_close)
        self.thread = threading.Thread(target=self.server.serve_forever, kwargs={"poll_interval": .02}, daemon=True)
        self.thread.start()
        self.addCleanup(self.server.shutdown)

    @property
    def token(self):
        if self._token is None:
            status, _, body = self.request(self.code, "/v1/pair", "POST", scheme="Pair")
            self.assertEqual(status, 200)
            self._token = json.loads(body)["readToken"]
        return self._token

    def request(self, token=None, path=RESOURCE, method="GET", tag=None, tls=None, scheme="Bearer"):
        conn = HTTPSConnection("127.0.0.1", self.server.server_address[1], context=tls or self.client, timeout=3)
        headers = {} if token is None else {"Authorization": scheme + " " + token}
        if tag is not None:
            headers["If-None-Match"] = tag
        try:
            conn.request(method, path, headers=headers)
            response = conn.getresponse()
            return response.status, dict(response.getheaders()), response.read()
        finally:
            conn.close()

    def test_empty_then_live_then_unchanged_then_updated(self):
        status, headers, body = self.request(self.token)
        self.assertEqual((status, json.loads(body)["quotas"]), (200, []))
        self.assertEqual(headers["Cache-Control"], "no-store")
        write_snapshot(self.path, "Claude Code", claude_rows({"rate_limits": {
            "five_hour": {"used_percentage": 25, "resets_at": 1810000000}
        }}), self.now)
        status, headers, body = self.request(self.token, tag=headers["ETag"])
        self.assertEqual((status, json.loads(body)["quotas"][0]["usedPercent"]), (200, 25))
        self.assertEqual(self.request(self.token, tag=headers["ETag"])[::2], (304, b""))
        write_snapshot(self.path, "Claude Code", [], self.now)
        self.assertEqual(self.request(self.token, tag=headers["ETag"])[0], 200)

    def test_requires_read_token_and_fixed_resource(self):
        self.assertEqual(self.request()[0], 403)
        self.assertEqual(self.request("wrong")[0], 403)
        self.assertEqual(self.request(self.token, "/")[0], 404)
        self.assertEqual(self.request(self.token, method="POST")[0], 404)

    def test_enrollment_is_single_use_and_separate_from_read_access(self):
        self.assertEqual(self.request(self.code)[0], 403)
        self.assertNotEqual(self.token, self.code)
        self.assertEqual(self.request(self.code, "/v1/pair", "POST", scheme="Pair")[0], 403)
        self.assertEqual(self.request(self.code)[0], 403)

    def test_expired_code_cannot_enroll(self):
        self.server.enroll_until = 0
        self.assertEqual(self.request(self.code, "/v1/pair", "POST", scheme="Pair")[0], 403)

    def test_other_session_certificate_does_not_authenticate_this_computer(self):
        _, other = identity("127.0.0.1")
        wrong = ssl.create_default_context(cadata=other.public_bytes(Encoding.PEM).decode())
        with self.assertRaises(ssl.SSLCertVerificationError):
            self.request(self.token, tls=wrong)

    def test_wire_allowlist_drops_unrelated_fields(self):
        stamp = self.now.isoformat()
        self.path.write_text(json.dumps({"updatedAt": stamp, "workspace": "unrelated", "quotas": [
            {"platform": "Claude Code", "window": "5h", "usedPercent": 50, "email": "unrelated"}
        ]}))
        data = wire_snapshot(self.path, self.now)
        self.assertNotIn(b"unrelated", data)
        self.assertEqual(set(json.loads(data)["quotas"][0]), {"platform", "window", "usedPercent", "measuredAt"})

    def test_invalid_source_never_exposes_file_or_fabricates_quota(self):
        self.path.write_text("{")
        self.assertEqual(self.request(self.token)[0], 503)

    def test_private_binding_only(self):
        self.assertEqual(lan_host("172.16.0.1"), "172.16.0.1")
        for address in ("0.0.0.0", "127.0.0.1", "8.8.8.8", "172.32.0.2", "::1", "localhost"):
            with self.subTest(address=address), self.assertRaises(ValueError):
                lan_host(address)

    def test_statusline_includes_only_account_windows(self):
        rows = claude_rows({"rate_limits": {"five_hour": {"used_percentage": 0},
                                             "seven_day": {"used_percentage": 100},
                                             "spend_limit": {"used_percentage": 33, "used_usd": 10}},
                            "context_window": {"used_percentage": 71}})
        self.assertEqual([row["usedPercent"] for row in rows], [0, 100, 33])
        self.assertNotIn("used_usd", rows[-1])
        with self.assertRaises(ValueError):
            claude_rows({"context_window": {"used_percentage": 99}})

    def test_codex_notification_triggers_full_reread(self):
        server = """
import json, sys
def get(): return json.loads(sys.stdin.readline())
def send(v): print(json.dumps(v),flush=True)
m=get();send(dict(id=m['id'],result={}))
assert get()['method']=='initialized'
for n in (10,11):
    m=get()
    assert m['method']=='account/rateLimits/read'
    send(dict(id=m['id'],result=dict(value=n)))
    if n==10:send(dict(method='account/rateLimits/updated',params={}))
sys.stdin.read()
"""
        stop = threading.Event()
        values = []
        def publish(reply):
            values.append(reply["value"])
            if len(values) == 2:
                stop.set()
        original = subprocess.Popen
        def fake(_args, **options):
            return original([sys.executable, "-u", "-c", server], **options)
        with patch("quota_export.subprocess.Popen", fake):
            read_codex(sys.executable, publish=publish, stop=stop, interval=60)
        self.assertEqual(values, [10, 11])


if __name__ == "__main__":
    unittest.main()
