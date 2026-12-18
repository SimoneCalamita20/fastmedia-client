"""Lavoro 92 della console (copia di console-91.py): finta console su 127.0.0.1:8800 per prove/prova-92.ps1 (dati inventati). Risponde a
registrazione, esito, controllo giornaliero (/api/pc/giro: la risposta e' giro-risposta.json se c'e') e serve il comando
della sede da /w/ (prove/comando-92/comando.ps1). Annota in ricevuti.jsonl solo la forma di quello che riceve (mai le password)."""
import json
import os
from http.server import BaseHTTPRequestHandler, HTTPServer

# RustDesk 1.5.5 ufficiale (https://github.com/rustdesk/rustdesk/releases/tag/1.5.5)
UFFICIALE = {"versione": "1.5.5", "impronte": {"rustdesk-1.5.5-x86_64.exe": "24102101febd3cecd44a31b015c36221bb21bd5369a580435252b43353888cd9"}}


class H(BaseHTTPRequestHandler):
    def _manda(self, b, tipo="application/json"):
        self.send_response(200); self.send_header("Content-Type", tipo); self.send_header("Content-Length", str(len(b)))
        self.end_headers(); self.wfile.write(b)

    def do_POST(self):
        n = int(self.headers.get("Content-Length") or 0)
        try:
            j = json.loads(self.rfile.read(n).decode("utf-8-sig"))
        except ValueError:
            j = {}
        rip = j.get("ripiego") if isinstance(j.get("ripiego"), dict) else {}
        riga = {"path": self.path, "id": j.get("id"), "hostname": j.get("hostname"), "password_lunga": len(j.get("password") or ""),
                "motivo": j.get("motivo"), "da": j.get("da"), "programma": j.get("programma"), "release": j.get("release"),
                "ufficiale": j.get("ufficiale"), "ripiego_motivo": rip.get("motivo"), "ripiego_password_lunga": len(rip.get("password") or ""),
                "esito": j.get("esito")}
        with open("ricevuti.jsonl", "a", encoding="utf-8") as f:
            f.write(json.dumps(riga) + "\n")
        if self.path.endswith("/registra"):
            risp = {"ok": True, "segreto": "segretoprova92"}
        elif self.path.endswith("/giro"):
            risp = {"ok": True, "ufficiale": UFFICIALE}
            if os.path.exists("giro-risposta.json"):
                risp.update(json.load(open("giro-risposta.json", encoding="utf-8-sig")))
        else:
            risp = {"ok": True}
        self._manda(json.dumps(risp).encode())

    def do_GET(self):
        if self.path.startswith("/w/"):
            return self._manda(open("prove/comando-92/comando.ps1", "rb").read(), "text/plain; charset=utf-8")
        if self.path == "/static/fastmedia.ico":
            return self._manda(open("msi/fastmedia.ico", "rb").read(), "image/x-icon")
        self.send_response(404); self.end_headers()

    def log_message(self, *a):
        pass


HTTPServer(("127.0.0.1", 8800), H).serve_forever()
