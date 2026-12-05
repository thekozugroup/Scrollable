"""Loopback-only web capture fixture. Killed by the caller before offline checks."""
import sys
import struct
import zlib
from http.server import BaseHTTPRequestHandler, HTTPServer
from pathlib import Path

ARTICLE = b"""<!doctype html><html><head><title>Redirected fixture</title>
<meta property="og:image" content="/cover.png"></head>
<body style="background:#208844"><nav>Navigation noise</nav><main><article><h1>Local reader fixture</h1>
<p>The offline paragraph survives shutdown.</p></article></main>
<script>document.body.dataset.live = 'ready'</script>
<img src="http://localhost:PORT/private-probe">
<img src="/same-origin-probe">
<img src="file:///etc/hosts">
</body></html>"""


def png_chunk(kind, data):
    return struct.pack(">I", len(data)) + kind + data + struct.pack(">I", zlib.crc32(kind + data))


COVER = (b"\x89PNG\r\n\x1a\n" + png_chunk(b"IHDR", struct.pack(">IIBBBBB", 24, 16, 8, 2, 0, 0, 0))
         + png_chunk(b"IDAT", zlib.compress((b"\x00" + b"\x20\x88\x44" * 24) * 16)) + png_chunk(b"IEND", b""))


class Fixture(BaseHTTPRequestHandler):
    def do_GET(self):
        port = self.server.server_port
        redirects = {
            "/start": "/article",
            "/file": "file:///etc/hosts",
            "/other-origin": f"http://localhost:{port}/private-probe",
            "/credentials": f"http://user:secret@127.0.0.1:{port}/article",
            "/loop": "/loop",
        }
        if self.path in redirects:
            self.send_response(302)
            self.send_header("Location", redirects[self.path])
            self.end_headers()
            return
        if self.path == "/download":
            self.send_response(200)
            self.send_header("Content-Type", "text/plain")
            self.send_header("Content-Disposition", " attachment; filename=x.txt")
            self.end_headers()
            self.wfile.write(b"download body")
            return
        if self.path in {"/cover.png", "/external-cover.png", "/default-cover.png", "/enabled-cover.png", "/disabled-cover.png"}:
            self.send_response(200)
            self.send_header("Content-Type", "image/png")
            self.end_headers()
            self.wfile.write(COVER)
            return
        if self.path not in {"/article", "/external-image", "/default-image", "/enabled-image", "/disabled-image", "/unsafe-image"}:
            self.send_error(404)
            return
        self.send_response(200)
        self.send_header("Content-Type", "text/html; charset=utf-8")
        self.end_headers()
        page = ARTICLE.replace(b"PORT", str(port).encode())
        if self.path in {"/external-image", "/default-image", "/enabled-image", "/disabled-image"}:
            cover_path = self.path.replace("-image", "-cover.png")
            page = page.replace(b"/cover.png", f"http://localhost:{port}{cover_path}".encode())
        elif self.path == "/unsafe-image":
            page = page.replace(b"/cover.png", b"file:///etc/hosts")
        self.wfile.write(page)


if __name__ == "__main__":
    with HTTPServer(("127.0.0.1", 0), Fixture) as server:
        Path(sys.argv[1]).write_text(str(server.server_port))
        server.serve_forever()
