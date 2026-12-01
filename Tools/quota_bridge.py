"""Read-only, certificate-pinned LAN quota bridge. Run in an interactive terminal."""
import argparse
import base64
from datetime import datetime, timedelta, timezone
import hashlib
import hmac
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
import ipaddress
import json
from pathlib import Path
import secrets
import ssl
import sys
import tempfile
import threading
import time

import qrcode
from cryptography import x509
from cryptography.hazmat.primitives import hashes, serialization
from cryptography.hazmat.primitives.asymmetric import ec
from cryptography.x509.oid import ExtendedKeyUsageOID, NameOID

from quota_export import codex_rows, local_snapshot, numeric, read_codex, timestamp, write_snapshot

LAN = tuple(map(ipaddress.ip_network, ("10.0.0.0/8", "172.16.0.0/12", "192.168.0.0/16")))
RESOURCE = "/v1/quota"
MAX_BYTES = 256_000


def lan_host(text):
    address = ipaddress.IPv4Address(text)
    if not any(address in network for network in LAN):
        raise ValueError("Choose the computer's private Wi-Fi or Ethernet IPv4 address.")
    return str(address)


def wire_time(value):
    if not isinstance(value, str):
        raise ValueError("Missing timestamp.")
    date = datetime.fromisoformat(value.replace("Z", "+00:00"))
    if date.tzinfo is None:
        raise ValueError("Missing time zone.")
    return timestamp(date)


def wire_snapshot(path, started):
    # Reconstruct the wire document from allowed fields, even for a user-supplied file.
    try:
        with path.open("rb") as handle:
            data = handle.read(MAX_BYTES + 1)
    except FileNotFoundError:
        return json.dumps(dict(updatedAt=timestamp(started), quotas=[])).encode()
    if len(data) > MAX_BYTES:
        raise ValueError("Snapshot too large.")
    source = json.loads(data)
    updated = wire_time(source["updatedAt"])
    if not isinstance(source["quotas"], list) or len(source["quotas"]) > 100:
        raise ValueError("Invalid windows.")
    rows = []
    seen = set()
    for raw in source["quotas"]:
        platform, window = raw["platform"], raw["window"]
        if any(not isinstance(v, str) or not 0 < len(v.strip()) <= 160 or not v.isprintable()
               for v in (platform, window)) or (platform, window) in seen:
            raise ValueError("Invalid window name.")
        seen.add((platform, window))
        row = dict(platform=platform, window=window, measuredAt=wire_time(raw.get("measuredAt") or updated))
        used, amount = raw.get("usedPercent"), raw.get("remainingAmount")
        if numeric(used) and 0 <= used <= 100:
            row["usedPercent"] = used
        elif numeric(amount) and amount >= 0:
            row["remainingAmount"] = amount
        else:
            raise ValueError("Invalid quota value.")
        if raw.get("resetsAt") is not None:
            row["resetsAt"] = wire_time(raw["resetsAt"])
        rows.append(row)
    result = json.dumps(dict(updatedAt=updated, quotas=rows), ensure_ascii=False, separators=(",", ":")).encode()
    if len(result) > MAX_BYTES:
        raise ValueError("Snapshot too large.")
    return result


def identity(host):
    key = ec.generate_private_key(ec.SECP256R1())
    name = x509.Name([x509.NameAttribute(NameOID.COMMON_NAME, "Duo LAN quota")])
    now = datetime.now(timezone.utc)
    cert = (x509.CertificateBuilder().subject_name(name).issuer_name(name).public_key(key.public_key())
            .serial_number(x509.random_serial_number()).not_valid_before(now - timedelta(minutes=5))
            .not_valid_after(now + timedelta(days=30))
            .add_extension(x509.SubjectAlternativeName([x509.IPAddress(ipaddress.ip_address(host))]), critical=False)
            .add_extension(x509.BasicConstraints(ca=False, path_length=None), critical=True)
            .add_extension(x509.ExtendedKeyUsage([ExtendedKeyUsageOID.SERVER_AUTH]), critical=False)
            .sign(key, hashes.SHA256()))
    tls = ssl.SSLContext(ssl.PROTOCOL_TLS_SERVER)
    tls.minimum_version = ssl.TLSVersion.TLSv1_3
    # OpenSSL needs a file at load time. Protect even that transient file with a random passphrase.
    password = secrets.token_urlsafe(32).encode()
    with tempfile.TemporaryDirectory(prefix="duo-tls-") as tmp:
        pem = Path(tmp) / "identity.pem"
        pem.write_bytes(cert.public_bytes(serialization.Encoding.PEM) +
                        key.private_bytes(serialization.Encoding.PEM, serialization.PrivateFormat.PKCS8,
                                          serialization.BestAvailableEncryption(password)))
        tls.load_cert_chain(str(pem), password=password)
    return tls, cert


class QuotaHandler(BaseHTTPRequestHandler):
    server_version = "Duo"
    sys_version = ""

    def log_message(self, *_args):
        pass

    def do_POST(self):
        if self.path != "/v1/pair":
            return self.send_error(404)
        if self.headers.get("Transfer-Encoding") or self.headers.get("Content-Length", "0") != "0":
            return self.send_error(400)
        auth = self.headers.get_all("Authorization", [])
        with self.server.pair_lock:
            expected = self.server.enrollment
            if (len(auth) != 1 or expected is None or time.monotonic() > self.server.enroll_until or
                    not hmac.compare_digest(auth[0].encode(), expected)):
                return self.send_error(403)
            token = secrets.token_urlsafe(32)
            self.server.authorization = ("Bearer " + token).encode()
            self.server.enrollment = None
        body = json.dumps({"readToken": token}).encode()
        self.send_response(200)
        self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(body)))
        self.send_header("Cache-Control", "no-store")
        self.send_header("Connection", "close")
        self.end_headers()
        self.wfile.write(body)

    def do_GET(self):
        if self.path != RESOURCE:
            return self.send_error(404)
        auth = self.headers.get_all("Authorization", [])
        expected = self.server.authorization
        if len(auth) != 1 or expected is None or not hmac.compare_digest(auth[0].encode(), expected):
            return self.send_error(403)
        try:
            body = wire_snapshot(self.server.path, self.server.started)
        except (OSError, ValueError, KeyError, TypeError, OverflowError):
            return self.send_error(503, "Quota source unavailable")
        tag = '"' + hashlib.sha256(body).hexdigest() + '"'
        same = self.headers.get("If-None-Match") == tag
        self.send_response(304 if same else 200)
        self.send_header("Cache-Control", "no-store")
        self.send_header("ETag", tag)
        self.send_header("Connection", "close")
        if not same:
            self.send_header("Content-Type", "application/json")
            self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        if not same:
            self.wfile.write(body)


class QuotaServer(ThreadingHTTPServer):
    daemon_threads = True
    allow_reuse_address = False

    def __init__(self, address, tls, token, path):
        self.tls = tls
        self.authorization = None
        self.enrollment = ("Pair " + token).encode()
        self.enroll_until = time.monotonic() + 300
        self.pair_lock = threading.Lock()
        self.path = path
        self.started = datetime.now(timezone.utc)
        self.slots = threading.BoundedSemaphore(8)
        super().__init__(address, QuotaHandler)

    def process_request(self, request, client_address):
        if not self.slots.acquire(blocking=False):
            self.shutdown_request(request)
            return
        super().process_request(request, client_address)

    def verify_request(self, request, client_address):
        return any(ipaddress.ip_address(client_address[0]) in network for network in LAN)

    def process_request_thread(self, request, client_address):
        try:
            request.settimeout(5)
            with self.tls.wrap_socket(request, server_side=True) as channel:
                self.finish_request(channel, client_address)
        except (OSError, ssl.SSLError):
            pass
        finally:
            request.close()
            self.slots.release()


def collect(path, executable, stop):
    def publish(result):
        write_snapshot(path, "Codex", codex_rows(result), datetime.now(timezone.utc))
    while not stop.is_set():
        try:
            read_codex(executable, publish=publish, stop=stop)
        except (OSError, ValueError, RuntimeError, KeyError):
            print("Codex unavailable. Keeping its previous sample; retrying in 30 s.", file=sys.stderr)
            stop.wait(30)


def show_qr(code):
    qr = qrcode.QRCode(border=4)
    qr.add_data(code)
    rows = qr.get_matrix()
    try:
        "▀".encode(sys.stdout.encoding or "utf-8")
    except UnicodeEncodeError:
        for row in rows:
            print("".join("\033[40m  " if cell else "\033[107m  " for cell in row) + "\033[0m")
        return
    # Two vertical modules per character fit ordinary terminal widths.
    blank = [False] * len(rows[0])
    for n in range(0, len(rows), 2):
        bottom = rows[n + 1] if n + 1 < len(rows) else blank
        print("".join(f"\033[{30 if a else 97};{40 if b else 107}m▀"
                      for a, b in zip(rows[n], bottom)) + "\033[0m")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--bind", required=True, type=lan_host, help="Private IPv4 of this computer")
    parser.add_argument("--port", type=int, default=8765)
    parser.add_argument("--snapshot", type=Path, default=local_snapshot())
    parser.add_argument("--codex", default="codex")
    parser.add_argument("--no-codex", action="store_true", help="Serve status-line providers only")
    args = parser.parse_args()
    if not sys.stdout.isatty():
        parser.error("Open an interactive terminal to view the private pairing code.")
    if not 1024 <= args.port <= 65535:
        parser.error("Choose a port between 1024 and 65535.")
    tls, cert = identity(args.bind)
    pin = base64.b64encode(cert.fingerprint(hashes.SHA256())).decode()
    token = secrets.token_urlsafe(32)
    stop = threading.Event()
    with QuotaServer((args.bind, args.port), tls, token, args.snapshot) as server:
        print("Pair within five minutes. This code can enroll one phone:")
        code = f"DUO1|{args.bind}|{args.port}|{pin}|{token}"
        print(code)
        print("Or scan this QR directly from Duo:")
        show_qr(code)
        print("Ctrl+C ends sharing and invalidates this session.")
        worker = None
        if not args.no_codex:
            worker = threading.Thread(target=collect, args=(args.snapshot, args.codex, stop), daemon=True)
            worker.start()
        try:
            server.serve_forever()
        except KeyboardInterrupt:
            pass
        finally:
            stop.set()
            server.server_close()
            if worker is not None:
                worker.join(timeout=6)


if __name__ == "__main__":
    main()
