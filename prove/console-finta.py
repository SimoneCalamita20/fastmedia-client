"""Finta console per le prove su Windows (lavoro 59): risponde alle chiamate del comando e salva quello che riceve."""
import json, sys
from http.server import BaseHTTPRequestHandler, HTTPServer

class H(BaseHTTPRequestHandler):
    def do_POST(self):
        n = int(self.headers.get("Content-Length") or 0)
        corpo = self.rfile.read(n)
        try:
            j = json.loads(corpo.decode("utf-8-sig"))
        except ValueError:
            j = {}
        with open("ricevuti.jsonl", "a", encoding="utf-8") as f:
            f.write(json.dumps({"path": self.path, "id": j.get("id"), "old_id": j.get("old_id"), "hostname": j.get("hostname"),
                                "password_lunga": len(j.get("password") or ""),
                                "motivo": j.get("motivo"), "da": j.get("da")}) + "\n")   # lavoro 84: /api/pc/esito
        risp = {"segreto": "segretoprova59"} if self.path.endswith("/registra") else {}
        b = json.dumps(risp).encode()
        self.send_response(200); self.send_header("Content-Type", "application/json"); self.send_header("Content-Length", str(len(b)))
        self.end_headers(); self.wfile.write(b)

    def do_GET(self):
        # l'MSI scarica il comando della sede da /w/<codice>
        if self.path.startswith("/w/"):
            b = open("prove/comando-acceso.ps1", "rb").read()
            self.send_response(200); self.send_header("Content-Type", "text/plain; charset=utf-8"); self.send_header("Content-Length", str(len(b)))
            self.end_headers(); self.wfile.write(b); return
        if self.path == "/static/fastmedia.ico":
            b = open("msi/fastmedia.ico", "rb").read()
            self.send_response(200); self.send_header("Content-Length", str(len(b))); self.end_headers(); self.wfile.write(b); return
        self.send_response(404); self.end_headers()

    def log_message(self, *a):
        pass

HTTPServer(("127.0.0.1", 8800), H).serve_forever()
