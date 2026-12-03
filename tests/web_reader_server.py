"""Loopback-only web capture fixture. Killed by the caller before offline checks."""
import sys
from http.server import BaseHTTPRequestHandler, HTTPServer
from pathlib import Path

ARTICLE = b"""<!doctype html><html><head><title>Redirected fixture</title></head>
<body><nav>Navigation noise</nav><main><article><h1>Local reader fixture</h1>
<p>The offline paragraph survives shutdown.</p></article></main>
<script>document.body.dataset.live = 'ready'</script>
<img src="http://localhost:PORT/private-probe">
<img src="/same-origin-probe">
<img src="file:///etc/hosts">
</body></html>"""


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
        if self.path != "/article":
            self.send_error(404)
            return
        self.send_response(200)
        self.send_header("Content-Type", "text/html; charset=utf-8")
        self.end_headers()
        self.wfile.write(ARTICLE.replace(b"PORT", str(port).encode()))


if __name__ == "__main__":
    with HTTPServer(("127.0.0.1", 0), Fixture) as server:
        Path(sys.argv[1]).write_text(str(server.server_port))
        server.serve_forever()
