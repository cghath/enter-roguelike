# A tiny local bridge between Roblox Studio and this folder: GET reads a file, POST writes one.
# Run it from the repo root:  python tools/bridge.py .
# It only listens on 127.0.0.1 and only touches files under the folder it's given.
# Studio reaches it through HttpService (see tools/export.lua), which needs HTTP requests switched on while it runs.
import http.server, os, sys, urllib.parse

ROOT = os.path.realpath(sys.argv[1] if len(sys.argv) > 1 else ".")


class Handler(http.server.BaseHTTPRequestHandler):
    def _path(self):
        rel = urllib.parse.unquote(self.path.lstrip("/").split("?")[0])
        full = os.path.realpath(os.path.join(ROOT, rel))
        if not full.startswith(ROOT + os.sep):
            return None
        return full

    def do_GET(self):
        full = self._path()
        if not full or not os.path.isfile(full):
            self.send_response(404)
            self.end_headers()
            return
        data = open(full, "rb").read()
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
        os.makedirs(os.path.dirname(full), exist_ok=True)
        with open(full, "wb") as f:
            f.write(data)
        self.send_response(200)
        self.end_headers()
        self.wfile.write(b"ok")

    def log_message(self, *a):
        pass


print("Bridge serving", ROOT, "on http://127.0.0.1:8765")
http.server.ThreadingHTTPServer(("127.0.0.1", 8765), Handler).serve_forever()
