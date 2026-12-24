"""Verify remote images using real HTTP with no dependency on an external host."""
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
import os
from pathlib import Path
import subprocess
import sys
from threading import Thread

requests = []
png = Path('site/assets/app.png').read_bytes()


class Images(BaseHTTPRequestHandler):
    def do_GET(self):
        requests.append(self.path)
        if self.path == '/image.png':
            self.send_response(302)
            self.send_header('Location', '/pixels.png')
            self.end_headers()
            return
        if self.path == '/large.png':
            self.send_response(200)
            self.send_header('Content-Length', str(24 * 1024 * 1024 + 1))
            self.end_headers()
            return
        if self.path != '/pixels.png' and not (self.path == '/missing.png' and requests.count(self.path) == 2):
            self.send_error(404)
            return
        self.send_response(200)
        self.send_header('Content-Type', 'image/png')
        self.send_header('Content-Length', str(len(png)))
        self.end_headers()
        self.wfile.write(png)


with ThreadingHTTPServer(('127.0.0.1', 0), Images) as server:
    Thread(target=server.serve_forever, daemon=True).start()
    try:
        env = dict(os.environ, FULLBLEED_IMAGE_TEST=f'http://127.0.0.1:{server.server_port}')
        for manual in (False, True):
            requests.clear()
            if manual:
                env['FULLBLEED_MANUAL_IMAGES'] = '1'
            subprocess.run([sys.executable, 'tests/smoke.py'], env=env, check=True)
            assert sorted(requests) == ['/image.png', '/large.png', '/missing.png', '/missing.png', '/pixels.png'], requests
    finally:
        server.shutdown()
