"""Run the macOS app checks on fifty loopback pages. Requires a graphical login."""
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path
import re
import subprocess
import sys
import threading


class Fixture(BaseHTTPRequestHandler):
    def do_GET(self):
        match = re.fullmatch(r"/tab/([0-9]+)", self.path)
        if not match:
            self.send_error(404)
            return
        n = match[1]
        page = f"<!doctype html><title>Page {n}</title><h1>Page {n}</h1>".encode()
        page += b"<p>A local test article.</p>" * 160
        self.send_response(200)
        self.send_header("Content-Type", "text/html")
        self.send_header("Content-Length", str(len(page)))
        self.end_headers()
        self.wfile.write(page)


def main():
    bundle = Path(sys.argv[1] if len(sys.argv) > 1 else ".build/Rattle.app")
    executable = bundle.resolve() / "Contents/MacOS/Rattle"
    with ThreadingHTTPServer(("127.0.0.1", 0), Fixture) as server:
        threading.Thread(target=server.serve_forever, daemon=True).start()
        try:
            subprocess.run([str(executable), "--self-test", f"--port={server.server_port}"],
                           timeout=200, check=True)
        finally:
            server.shutdown()


if __name__ == "__main__":
    main()
