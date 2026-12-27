#!/usr/bin/env python3
"""Serves tools/extract/ to headless Chromium and stores POSTed assets.

Usage: python3 tools/extract/serve.py [--timeout 300]
GET  /<path>            -> files from tools/extract/
POST /save?name=<file>  -> body written to tools/extract/out/<file>
POST /done              -> clean exit
POST /fail?msg=...      -> non-zero exit with message
"""
import argparse
import pathlib
import subprocess
import sys
import tempfile
import threading
import time
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from urllib.parse import urlparse, parse_qs, unquote

ROOT = pathlib.Path(__file__).resolve().parent
OUT = ROOT / "out"
OUT.mkdir(exist_ok=True)

state = {"done": False, "fail": None}
CONTENT_TYPES = {
    ".html": "text/html", ".js": "text/javascript", ".json": "application/json",
    ".css": "text/css", ".png": "image/png", ".svg": "image/svg+xml",
}


class Handler(BaseHTTPRequestHandler):
    def log_message(self, *args):
        pass

    def _reply(self, code, body=b"", ctype="text/plain"):
        self.send_response(code)
        self.send_header("Content-Type", ctype)
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        if body:
            self.wfile.write(body)

    def do_GET(self):
        path = urlparse(self.path).path
        if path in ("/", "/extract.html"):
            path = "/extract.html"
        file = (ROOT / path.lstrip("/")).resolve()
        if not str(file).startswith(str(ROOT)) or not file.is_file():
            self._reply(404, b"not found")
            return
        self._reply(200, file.read_bytes(), CONTENT_TYPES.get(file.suffix, "application/octet-stream"))

    def do_POST(self):
        query = parse_qs(urlparse(self.path).query)
        length = int(self.headers.get("Content-Length", 0))
        body = self.rfile.read(length)
        if self.path.startswith("/done"):
            state["done"] = True
            self._reply(200, b"ok")
            return
        if self.path.startswith("/fail"):
            state["fail"] = unquote(query.get("msg", ["unknown"])[0])
            self._reply(200, b"ok")
            return
        if self.path.startswith("/save"):
            name = unquote(query.get("name", [""])[0])
            if not name or "/" in name or "\\" in name or ".." in name:
                self._reply(400, b"bad name")
                return
            (OUT / name).write_bytes(body)
            self._reply(204)
            return
        self._reply(404, b"unknown endpoint")


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--timeout", type=float, default=300)
    args = ap.parse_args()

    server = ThreadingHTTPServer(("127.0.0.1", 8123), Handler)
    threading.Thread(target=server.serve_forever, daemon=True).start()

    profile = tempfile.mkdtemp(prefix="neon-extract-")
    proc = subprocess.Popen([
        "chromium", "--headless=new", "--disable-gpu", "--no-sandbox",
        "--disable-dev-shm-usage", "--user-data-dir=" + profile,
        "--window-size=800,600", "http://127.0.0.1:8123/extract.html",
    ], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)

    deadline = time.time() + args.timeout
    while time.time() < deadline and not state["done"] and not state["fail"]:
        if proc.poll() is not None:
            state["fail"] = state["fail"] or "chromium exited early"
            break
        time.sleep(0.25)
    proc.kill()
    server.shutdown()
    if state["fail"]:
        print("EXTRACT FAILED:", state["fail"], file=sys.stderr)
        sys.exit(1)
    if not state["done"]:
        print("EXTRACT TIMEOUT", file=sys.stderr)
        sys.exit(1)
    files = sorted(p.name for p in OUT.iterdir())
    print(f"EXTRACT OK: {len(files)} files -> {OUT}")
    for name in files:
        size = (OUT / name).stat().st_size
        print(f"  {name} {size}")


if __name__ == "__main__":
    main()
