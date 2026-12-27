"""Run after bash Tests/ask.sh. Binds loopback for the test only and fails if Ollama is already running."""
import json
import subprocess
from http.server import BaseHTTPRequestHandler, HTTPServer
from pathlib import Path
from threading import Thread


class Handler(BaseHTTPRequestHandler):
    def log_message(self, *args):
        pass

    def respond(self, payload):
        self.send_response(200)
        self.send_header("Content-Type", "application/json")
        self.end_headers()
        self.wfile.write(json.dumps(payload).encode())

    def do_GET(self):
        assert self.path == "/api/tags"
        rows = [dict(name=name, size=123456789) for name in (
            "chat", "cloud:latest", "alias", "embeddings", "redirect", "unverified")]
        rows.extend([dict(name="remote", size=987654321, remote_host="remote"),
                     dict(name="ref", size=987654321, remote_model="chat"), dict(name="tiny", size=800)])
        self.respond({"models": rows})

    def do_POST(self):
        body = json.loads(self.rfile.read(int(self.headers["Content-Length"])))
        name = body["model"]
        if self.path == "/api/show":
            assert list(body) == ["model"]
            info = {"model_info": {"general.parameter_count": 4000000000}, "capabilities": ["completion", "thinking"]}
            if name == "alias":
                info["remote_model"] = "chat"
            if name == "embeddings":
                info["capabilities"] = ["embedding"]
            if name == "unverified":
                info["model_info"] = {}
            self.respond(info)
        elif self.path == "/api/chat":
            if name == "redirect":
                self.send_response(307)
                self.send_header("Location", "/forbidden")
                self.end_headers()
                return
            assert name == "chat" and not body["stream"] and not body["think"] and body["keep_alive"] == 0
            assert [m["role"] for m in body["messages"]] == ["system", "user"]
            assert "private-" not in str(body)
            self.server.answers.append(name)
            self.respond({"message": {"content": "local success"}})
        else:
            self.server.unexpected.append(self.path)
            self.send_error(400)


if __name__ == "__main__":
    with HTTPServer(("127.0.0.1", 11434), Handler) as server:
        server.answers, server.unexpected = [], []
        thread = Thread(target=server.serve_forever, daemon=True)
        thread.start()
        try:
            subprocess.run([Path(__file__).resolve().parents[1] / ".build/ask-tests", "--fixture"],
                           check=True, timeout=20)
            assert server.answers == ["chat"] and not server.unexpected
        finally:
            server.shutdown()
            thread.join()
