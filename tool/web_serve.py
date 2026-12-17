"""Serves build/web like Vercel does: a real file when it exists, else index.html.

Usage: python3 tool/web_serve.py <dir> <port>
"""
import functools
import http.server
import os
import sys


class SpaHandler(http.server.SimpleHTTPRequestHandler):
    def send_head(self):
        path = self.translate_path(self.path)
        if not os.path.exists(path) or (
            os.path.isdir(path) and not os.path.exists(os.path.join(path, "index.html"))
        ):
            self.path = "/index.html"
        return super().send_head()

    def log_message(self, *args):
        pass


SpaHandler.extensions_map[".wasm"] = "application/wasm"
SpaHandler.extensions_map[".mjs"] = "text/javascript"

if __name__ == "__main__":
    root, port = sys.argv[1], int(sys.argv[2])
    handler = functools.partial(SpaHandler, directory=root)
    http.server.ThreadingHTTPServer(("127.0.0.1", port), handler).serve_forever()
