"""Stands in for the shopping list app: answers like it, and prints what it got"""

import http.server


class Listan(http.server.BaseHTTPRequestHandler):
    def do_POST(self):
        print(
            self.path,
            self.rfile.read(int(self.headers["Content-Length"])).decode(),
            flush=True,
        )
        self.send_response(200)
        self.send_header("Content-Type", "application/json")
        self.end_headers()
        self.wfile.write(b'{"list_name": "Veckohandling"}')


http.server.HTTPServer(("127.0.0.1", 9000), Listan).serve_forever()
