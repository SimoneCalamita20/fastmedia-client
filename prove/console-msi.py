"""Finta console su 127.0.0.1:8800 per le prove dell'MSI unico. Dati inventati. Le risposte si leggono da risposte.json."""
import json
import os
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

    def do_GET(self):
        with open("scaricati.txt", "a", encoding="utf-8") as f:   # lavoro 83: cosa ha scaricato il controllo giornaliero
            f.write(self.path + "\n")
        if self.path.startswith("/rel/"):   # lavoro 83: release «di prova» di FastmediaAssistenza, file locali del runner
            n = self.path.split("/")[2]
            f = os.path.join("rel-prova", n + ".exe")
            ok = n.replace(".", "").replace("-", "").isalnum() and os.path.exists(f)
            b = open(f, "rb").read() if ok else b""
            self.send_response(200 if ok else 404); self.send_header("Content-Length", str(len(b))); self.end_headers()
            self.wfile.write(b); return
        if self.path.startswith("/w/"):   # comando della sede (caso «documento»): solo le righe che servono
            b = open("w.txt", "rb").read()
            self.send_response(200); self.send_header("Content-Type", "text/plain; charset=utf-8")
            self.send_header("Content-Length", str(len(b))); self.end_headers(); self.wfile.write(b); return
        # l'icona che scarica il comando dell'accesso diretto
        ok = self.path == "/static/fastmedia.ico"
        b = open("msi/fastmedia.ico", "rb").read() if ok and os.path.exists("msi/fastmedia.ico") else b"icona finta"
        self.send_response(200 if ok else 404); self.send_header("Content-Length", str(len(b) if ok else 0)); self.end_headers()
        if ok: self.wfile.write(b)

    def log_message(self, *a):
        pass


HTTPServer(("127.0.0.1", 8800), H).serve_forever()
