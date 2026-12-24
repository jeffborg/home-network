#!/usr/bin/env python3
"""Streams the desktop's sound as raw PCM to each client; audio.js plays it."""
import subprocess
import time
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

CHUNK = 48000 * 2 * 2 // 50  # 20 ms of 48 kHz 16-bit stereo


class Handler(BaseHTTPRequestHandler):
    def do_GET(self):
        self.send_response(200)
        self.send_header("Content-Type", "application/octet-stream")
        self.send_header("Cache-Control", "no-store")
        self.end_headers()
        parec = subprocess.Popen(
            ["parec", "--raw", "--device=desktop.monitor", "--format=s16le",
             "--rate=48000", "--channels=2", "--latency-msec=20"],
            stdout=subprocess.PIPE)
        sent = 0.0
        try:
            while chunk := parec.stdout.read(CHUNK):
                # Skip silence, but write once a second to notice a client leaving
                if any(chunk) or time.monotonic() - sent > 1:
                    self.wfile.write(chunk)
                    sent = time.monotonic()
        except OSError:
            pass
        finally:
            parec.kill()
            parec.wait()

    def log_message(self, *args):
        pass


ThreadingHTTPServer(("", 4901), Handler).serve_forever()
