# A tiny local bridge between Roblox Studio and this folder: GET reads a file, POST writes one.
# Run it from the repo root:  python tools/bridge.py .
# It only listens on 127.0.0.1 and only touches files under the folder it's given.
# Studio reaches it through HttpService (see tools/export.lua), which needs HTTP requests switched on while it runs.
# Binary files (model backups) travel as base64 text, since HttpService only sends text: add ?b64=1 to a GET to get
# the file as base64, or to a POST to send base64 that's decoded before writing. ?append=1 on a POST adds to the file
# instead of replacing it, so a big file can be sent in pieces.
import base64, http.server, os, sys, urllib.parse

ROOT = os.path.realpath(sys.argv[1] if len(sys.argv) > 1 else ".")


class Handler(http.server.BaseHTTPRequestHandler):
    def _path(self):
        rel = urllib.parse.unquote(self.path.lstrip("/").split("?")[0])
        full = os.path.realpath(os.path.join(ROOT, rel))
        if not full.startswith(ROOT + os.sep):
            return None
        return full

    def _query(self):
        return urllib.parse.parse_qs(urllib.parse.urlparse(self.path).query)

    def do_GET(self):
        full = self._path()
        if not full or not os.path.isfile(full):
            self.send_response(404)
            self.end_headers()
            return
        data = open(full, "rb").read()
        if "b64" in self._query():
            data = base64.b64encode(data)
        self.send_response(200)
        self.send_header("Content-Type", "text/plain; charset=utf-8")
        self.send_header("Content-Length", str(len(data)))
        self.end_headers()
        self.wfile.write(data)

    def do_POST(self):
        full = self._path()
        if not full:
            self.send_response(403)
            self.end_headers()
            return
        n = int(self.headers.get("Content-Length", 0))
        data = self.rfile.read(n)
        query = self._query()
        if "b64" in query:
            data = base64.b64decode(data)
        os.makedirs(os.path.dirname(full), exist_ok=True)
        with open(full, "ab" if "append" in query else "wb") as f:
            f.write(data)
        self.send_response(200)
        self.end_headers()
        self.wfile.write(b"ok")

    def log_message(self, *a):
        pass


print("Bridge serving", ROOT, "on http://127.0.0.1:8765")
http.server.ThreadingHTTPServer(("127.0.0.1", 8765), Handler).serve_forever()
