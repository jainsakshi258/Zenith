from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
import json
import os


class Handler(BaseHTTPRequestHandler):
    def do_GET(self) -> None:
        if self.path == "/healthz":
            body = b'{"status":"ok"}'
            self.send_response(200)
        elif self.path == "/":
            body = json.dumps(
                {"service": "zenith-checkout-demo", "status": "ready"}
            ).encode()
            self.send_response(200)
        else:
            body = b'{"error":"not found"}'
            self.send_response(404)

        self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)

    def log_message(self, format_string: str, *args: object) -> None:
        print(
            json.dumps(
                {
                    "level": "INFO",
                    "message": format_string % args,
                    "client": self.client_address[0],
                }
            ),
            flush=True,
        )


def main() -> None:
    host = os.environ.get("HOST", "0.0.0.0")
    port = int(os.environ.get("PORT", "8080"))
    server = ThreadingHTTPServer((host, port), Handler)
    print(json.dumps({"level": "INFO", "message": "server_started", "port": port}))
    try:
        server.serve_forever()
    except KeyboardInterrupt:
        print(json.dumps({"level": "INFO", "message": "server_stopping"}))
    finally:
        server.server_close()


if __name__ == "__main__":
    main()
