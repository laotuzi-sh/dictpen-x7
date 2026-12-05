import http.server, socketserver, threading, sys

class H(http.server.BaseHTTPRequestHandler):
    def do_GET(self):
        body = b"WEAKRIG-OK\n"
        self.send_response(200)
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)
    def log_message(self, *a):
        pass

with socketserver.TCPServer(("0.0.0.0", 18080), H) as s:
    print("listening 18080", flush=True)
    s.serve_forever()
