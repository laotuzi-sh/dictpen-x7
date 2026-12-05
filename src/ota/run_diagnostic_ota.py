import argparse
import json
import os
import re
import threading
import time
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from urllib.parse import urlsplit


OTA_PATH = "/product/1715159243/b818ddbbf6baa464/ota/checkVersion"


def make_servers(ip, directory):
    image_path = os.path.join(directory, "fw_full_4.8.6_diag_no_write.img")
    metadata_path = os.path.join(directory, "ota_diagnostic.json")
    with open(metadata_path, "r", encoding="utf-8") as stream:
        metadata = json.load(stream)
    filename = os.path.basename(image_path)
    url = "http://%s:14514/%s" % (ip, filename)
    metadata["data"]["version"]["bakUrl"] = url
    metadata["data"]["version"]["deltaUrl"] = url
    response = json.dumps(metadata, ensure_ascii=False, separators=(",", ":")).encode("utf-8")
    image_size = os.path.getsize(image_path)

    class ApiHandler(BaseHTTPRequestHandler):
        def log_message(self, fmt, *args):
            print("[OTA] " + fmt % args, flush=True)

        def send_json(self, payload):
            body = json.dumps(payload, ensure_ascii=False, separators=(",", ":")).encode("utf-8")
            self.send_response(200)
            self.send_header("Content-Type", "application/json;charset=UTF-8")
            self.send_header("Content-Length", str(len(body)))
            self.send_header("Connection", "close")
            self.end_headers()
            self.wfile.write(body)

        def log_request_info(self, method, body=b""):
            path = urlsplit(self.path).path
            target = "ota_report.log" if path.startswith("/product/") else "ota_unknown.log"
            with open(os.path.join(directory, target), "ab") as stream:
                stream.write(
                    (
                        "%s %s PATH=%s BODY=%s\n"
                        % (
                            time.strftime("%Y-%m-%d %H:%M:%S"),
                            method,
                            path,
                            body.decode("utf-8", "replace"),
                        )
                    ).encode("utf-8")
                )
            print("[OTA] %s %s bytes=%d from %s" % (method, path, len(body), self.client_address[0]), flush=True)

        def do_POST(self):
            length = int(self.headers.get("Content-Length", "0"))
            body = self.rfile.read(length)
            path = urlsplit(self.path).path
            self.log_request_info("POST", body)
            if path == OTA_PATH:
                self.send_json(metadata)
                return
            if path.endswith("/ota/checkVersion"):
                self.send_json(metadata)
                return
            self.send_json({"status": 1000, "msg": "success", "data": {}})

        def do_GET(self):
            if self.path == "/health":
                body = b"ok\n"
                self.send_response(200)
                self.send_header("Content-Length", str(len(body)))
                self.end_headers()
                self.wfile.write(body)
                return
            self.log_request_info("GET")
            self.send_json({"status": 1000, "msg": "success", "data": {}})

    class ImageHandler(BaseHTTPRequestHandler):
        protocol_version = "HTTP/1.1"

        def log_message(self, fmt, *args):
            print("[IMG] " + fmt % args, flush=True)

        def parse_range(self):
            value = self.headers.get("Range")
            if not value:
                return None
            match = re.fullmatch(r"bytes=(\d*)-(\d*)", value.strip())
            if not match:
                raise ValueError("Unsupported Range")
            first, last = match.groups()
            if not first and not last:
                raise ValueError("Empty Range")
            if not first:
                length = int(last)
                start = max(0, image_size - length)
                end = image_size - 1
            else:
                start = int(first)
                end = int(last) if last else image_size - 1
                end = min(end, image_size - 1)
            if start < 0 or start >= image_size or end < start:
                raise ValueError("Range outside file")
            return start, end

        def serve(self, send_body):
            if urlsplit(self.path).path != "/" + filename:
                self.send_error(404)
                return
            try:
                byte_range = self.parse_range()
            except ValueError:
                self.send_response(416)
                self.send_header("Content-Range", "bytes */%d" % image_size)
                self.send_header("Content-Length", "0")
                self.end_headers()
                return
            start, end = byte_range or (0, image_size - 1)
            length = end - start + 1
            self.send_response(206 if byte_range else 200)
            self.send_header("Content-Type", "application/octet-stream")
            self.send_header("Accept-Ranges", "bytes")
            self.send_header("Content-Length", str(length))
            if byte_range:
                self.send_header("Content-Range", "bytes %d-%d/%d" % (start, end, image_size))
            self.end_headers()
            if not send_body:
                return
            print("[IMG] %s bytes=%d-%d" % (self.command, start, end), flush=True)
            with open(image_path, "rb") as stream:
                stream.seek(start)
                remaining = length
                while remaining:
                    data = stream.read(min(1024 * 1024, remaining))
                    if not data:
                        break
                    self.wfile.write(data)
                    remaining -= len(data)

        def do_GET(self):
            self.serve(True)

        def do_HEAD(self):
            self.serve(False)

    api = ThreadingHTTPServer((ip, 80), ApiHandler)
    image = ThreadingHTTPServer((ip, 14514), ImageHandler)
    return api, image


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description="Serve the X7 no-write diagnostic OTA on the Windows hotspot")
    parser.add_argument("--ip", default="192.168.137.1", help="Windows hotspot IP; verify with ipconfig")
    parser.add_argument("--dir", default=os.path.dirname(os.path.abspath(__file__)))
    args = parser.parse_args()
    api_server, image_server = make_servers(args.ip, args.dir)
    thread = threading.Thread(target=image_server.serve_forever, daemon=True)
    thread.start()
    print("OTA API: http://%s:80%s" % (args.ip, OTA_PATH), flush=True)
    print("Image:   http://%s:14514/fw_full_4.8.6_diag_no_write.img" % args.ip, flush=True)
    print("Diagnostic package exits before the partition installer. Press Ctrl+C to stop.", flush=True)
    try:
        api_server.serve_forever()
    except KeyboardInterrupt:
        pass
    finally:
        api_server.shutdown()
        image_server.shutdown()
