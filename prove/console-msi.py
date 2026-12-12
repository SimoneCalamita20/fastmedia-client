"""Finta console su 127.0.0.1:8800 per le prove dell'MSI unico. Dati inventati. Le risposte si leggono da risposte.json."""
import json
from http.server import BaseHTTPRequestHandler, HTTPServer


class H(BaseHTTPRequestHandler):
    def do_POST(self):
        j = json.loads(self.rfile.read(int(self.headers.get("Content-Length") or 0)).decode("utf-8"))
        with open("ricevuti.jsonl", "a", encoding="utf-8") as f:
            f.write(json.dumps(dict(j, path=self.path)) + "\n")
        r = json.load(open("risposte.json", encoding="utf-8")).get(self.path.rsplit("/", 1)[1], {"ok": True})
        b = json.dumps(r).encode()
        self.send_response(int(r.pop("stato", 200))); self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(b))); self.end_headers(); self.wfile.write(b)

    def log_message(self, *a):
        pass


HTTPServer(("127.0.0.1", 8800), H).serve_forever()
