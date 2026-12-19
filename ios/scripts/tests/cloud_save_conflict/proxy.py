import base64
import http.client
import json
import re
from http.server import BaseHTTPRequestHandler, HTTPServer

state = {}
def upstream(method, path, headers=None, body=None):
    conn = http.client.HTTPConnection("127.0.0.1", 18780, timeout=5)
    try:
        conn.request(method, path, body=body, headers=headers or {})
        resp = conn.getresponse()
        return resp.status, resp.read()
    finally:
        conn.close()

def remote():
    status, body = upstream("GET", "/api/v1/save", state["header"])
    assert status == 200
    return json.loads(body)

def server_write(revision):
    row = remote()
    assert row["revision"] == revision
    game = json.loads(base64.b64decode(row["payload"]))
    game["playLocation"] = "village"
    game["qaRemoteMarker"] = revision
    payload = base64.b64encode(json.dumps(game).encode()).decode()
    body = json.dumps({"revision": revision, "payload": payload}).encode()
    status, content = upstream("PUT", "/api/v1/save", dict(state["header"], **{"Content-Type": "application/json"}), body)
    assert status == 200 and json.loads(content)["revision"] == revision + 1
    state["expected_remote"] = {"revision": revision + 1, "payload": payload}
    assert remote() == state["expected_remote"]

class Handler(BaseHTTPRequestHandler):
    def log_message(self, *args):
        pass

    def reply(self, status, body=b""):
        self.send_response(status)
        self.send_header("Content-Length", str(len(body)))
        if body:
            self.send_header("Content-Type", "application/json")
        self.end_headers()
        self.wfile.write(body)

    def route(self):
        if self.path.startswith("/qa/"):
            self.control(self.path[4:])
            return
        assert self.path in {"/api/v1/accounts", "/api/v1/save"}
        length = int(self.headers.get("Content-Length", "0"))
        body = self.rfile.read(length) if length else None
        headers = {key: self.headers[key] for key in ("Authorization", "Content-Type") if key in self.headers}
        if self.path == "/api/v1/accounts":
            assert self.command == "POST" and "header" not in state and not headers
        else:
            assert headers["Authorization"] == state["header"]["Authorization"]
        if self.command == "PUT" and state.pop("race_armed", False):
            # Commit a separate request after the app confirms, before its PUT reaches Spring.
            server_write(4)
        status, result = upstream(self.command, self.path, headers, body)
        if status == 201:
            token = json.loads(result)["token"]
            assert re.fullmatch(r"[A-Za-z0-9_-]{43}", token)
            state["header"] = {"Authorization": "Bearer " + token}
        if self.path == "/api/v1/save":
            revision = json.loads(body)["revision"] if self.command == "PUT" else None
            state.setdefault("app_events", []).append((self.command, revision, status))
        self.reply(status, result)

    def control(self, label):
        if label == "ready":
            self.reply(204)
            return
        if label == "local":
            digest = self.rfile.read(int(self.headers["Content-Length"]))
            assert re.fullmatch(rb"[a-f0-9]{64}", digest)
            state["local"] = digest
        elif label == "baseline":
            state["local_baseline"] = state.pop("local")
            assert state["app_events"][-1] == ("PUT", 0, 200)
        elif label == "seed":
            server_write(1)
        elif label == "cancelled":
            assert remote() == state["expected_remote"]
            assert [e for e in state["app_events"] if e[0] == "PUT"] == [("PUT", 0, 200)]
        elif label == "unchanged":
            assert state.pop("local") == state["local_baseline"]
        elif label == "disconnect-baseline":
            state["disconnect_baseline"] = state.pop("local")
        elif label == "local-after-disconnect":
            assert state.pop("local") == state["disconnect_baseline"]
        elif label == "confirmed":
            assert [e for e in state["app_events"] if e[0] == "PUT"] == [("PUT", 0, 200), ("PUT", 2, 200)]
            saved = remote()
            assert saved["revision"] == 3
            assert json.loads(base64.b64decode(saved["payload"]))["playLocation"] == "board"
        elif label == "seed-race":
            server_write(3)
        elif label == "race":
            assert remote() == state["expected_remote"]
            state["race_armed"] = True
            state["race_start"] = len(state["app_events"])
        elif label == "conflict":
            assert [e for e in state["app_events"] if e[0] == "PUT"] == [("PUT", 0, 200), ("PUT", 2, 200), ("PUT", 4, 409)]
            assert state["app_events"][state["race_start"]:] == [("PUT", 4, 409)]
            assert remote() == state["expected_remote"]
        elif label == "disconnected":
            assert state["app_events"][-1] == ("GET", None, 200)
            assert remote() == state["expected_remote"]
        else:
            raise AssertionError
        print("QA_API", label, "passed", flush=True)
        self.reply(204)

    def do_GET(self):
        self.dispatch()
    do_POST = do_PUT = do_GET

    def dispatch(self):
        try:
            self.route()
        except Exception:
            print("QA_API assertion failed", flush=True)
            self.reply(412)

with HTTPServer(("127.0.0.1", 18781), Handler) as server:
    server.serve_forever()
