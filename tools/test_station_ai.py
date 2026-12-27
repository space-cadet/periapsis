"""One fictional Godot turn via OpenRouter. Supply OPENROUTER_API_KEY to this process only."""
import json
import os
import secrets
import subprocess
import threading
import urllib.request
from http.server import BaseHTTPRequestHandler, HTTPServer
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
TOKEN = secrets.token_hex(24)
KEY = os.environ.pop("OPENROUTER_API_KEY")


class Turn(BaseHTTPRequestHandler):
    def log_message(self, *args):
        pass

    def do_POST(self):
        if self.path != "/" + TOKEN:
            self.send_error(404)
            return
        length = int(self.headers["Content-Length"])
        if length > 4096:
            self.send_error(413)
            return
        messages = json.loads(self.rfile.read(length))["messages"]
        if (len(messages) != 2 or messages[0]["role"] != "system"
                or not messages[0]["content"].startswith("You are Pip, the station guide.")
                or messages[1] != {"role": "user", "content": "Where is the observation gallery?"}):
            self.send_error(400)
            return
        payload = {"model": "openai/gpt-4o-mini", "messages": messages,
                   "temperature": 0, "max_tokens": 64}
        request = urllib.request.Request(
            "https://openrouter.ai/api/v1/chat/completions",
            data=json.dumps(payload).encode(),
            headers={"Authorization": "Bearer " + KEY, "Content-Type": "application/json"})
        try:
            with urllib.request.urlopen(request, timeout=25) as result:
                reply = json.load(result)
            data = json.dumps({"message": reply["choices"][0]["message"]}).encode()
            print(reply["model"], reply.get("usage", {}).get("total_tokens"), "tokens", flush=True)
        except Exception as error:
            print("Provider error", type(error).__name__, getattr(error, "code", ""), flush=True)
            self.send_error(502)
            return
        self.send_response(200)
        self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(data)))
        self.end_headers()
        self.wfile.write(data)


with HTTPServer(("127.0.0.1", 0), Turn) as server:
    threading.Thread(target=server.handle_request, daemon=True).start()
    env = dict(os.environ, ASTERION_TEST_ENDPOINT=f"http://127.0.0.1:{server.server_port}/{TOKEN}")
    godot = os.getenv("GODOT", str(Path.home() / "Applications/Godot.app/Contents/MacOS/Godot"))
    subprocess.run([godot, "--headless", "--path", "game", "-s", "tests/station_chat_test.gd"],
                   cwd=ROOT, env=env, timeout=48, check=True)
