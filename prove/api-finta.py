"""Finto «Server API» su 127.0.0.1:8800 per le foto della finestra (prove/finestra.ps1). Dati inventati.
Il modo sta in api-modo.txt e si puo' cambiare mentre gira:
  vecchia  sede di oggi: tutto quello che non e' dei PC risponde 410 (messaggio del server/Caddyfile di oggi)
  nuova    sede corretta: /api/currentUser risponde 401, il resto 410 col messaggio nuovo
  console  console dei tecnici: login, rubrica «Clienti Fastmedia» (forma delle risposte di master/app/client_api.py)
Ogni chiamata finisce in api-chiamate.txt (metodo, percorso, risposta): mai il corpo, che ha password e token."""
import json
import os
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

VECCHIO = "Questo server non ha piu' il pannello: nel programma RustDesk dei tecnici il server API e' la console Fastmedia."
NUOVO = ("Qui non serve accedere: per farti aiutare bastano l'ID e la password che vedi nel programma. "
         "Se sei un tecnico Fastmedia, usa il programma per i tecnici che trovi nella console.")
TOKEN = "tokenfintodiprova"
UTENTE = {"name": "tecnico.prova", "display_name": "tecnico.prova", "email": "", "note": "", "avatar": "", "status": 1,
          "is_admin": False, "info": {}}
PC = [{"id": "320000001@sede-a.prova.invalid?key=CHIAVEFINTA", "alias": "PC-CONTABILITA", "hostname": "PC-CONTABILITA",
       "username": "maria", "platform": "Windows", "tags": ["Studio Prova"], "hash": "", "password": ""},
      {"id": "320000002@sede-a.prova.invalid?key=CHIAVEFINTA", "alias": "PC-MAGAZZINO", "hostname": "PC-MAGAZZINO",
       "username": "luigi", "platform": "Windows", "tags": ["Officina Prova"], "hash": "", "password": ""}]


class H(BaseHTTPRequestHandler):
    def rispondi(self, stato, dati):
        b = b"" if dati is None else (dati if isinstance(dati, str) else json.dumps(dati)).encode()
        with open("api-chiamate.txt", "a", encoding="utf-8") as f:
            f.write(f"{self.command} {self.path} -> {stato}\n")
        self.send_response(stato); self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(b))); self.end_headers(); self.wfile.write(b)

    def gestisci(self):
        corpo = self.rfile.read(int(self.headers.get("Content-Length") or 0))
        p = self.path.split("?")[0]
        modo = open("api-modo.txt", encoding="ascii").read().strip()
        if p in ("/api/heartbeat", "/api/sysinfo", "/api/sysinfo_ver") or p.startswith("/api/audit/"):
            return self.rispondi(200, "SYSINFO_UPDATED" if p == "/api/sysinfo" else {})
        if modo != "console":
            if modo == "nuova" and p == "/api/currentUser":
                return self.rispondi(401, {"error": "Accesso scaduto."})
            return self.rispondi(410, {"error": NUOVO if modo == "nuova" else VECCHIO})
        if p == "/api/login-options":
            return self.rispondi(200, ["oidc/Microsoft"])
        if p == "/api/login":
            j = json.loads(corpo or b"{}")
            if j.get("username") == "tecnico.prova" and j.get("password") == "passwordfinta":
                return self.rispondi(200, {"type": "access_token", "access_token": TOKEN, "user": UTENTE})
            return self.rispondi(401, {"error": "Utente o password non validi"})
        if p == "/api/oidc/auth":
            return self.rispondi(200, {"code": "codicefinto", "url": "http://127.0.0.1:8800/finta-microsoft"})
        if p == "/api/oidc/auth-query":
            # come la console: «No authed oidc is found» finche' il browser non ha finito
            if not os.path.exists("oidc.txt"):
                return self.rispondi(400, {"error": "No authed oidc is found"})
            return self.rispondi(200, {"type": "access_token", "access_token": TOKEN, "user": UTENTE})
        if p == "/finta-microsoft":
            open("oidc.txt", "w").write("si")
            return self.rispondi(200, "Pagina finta al posto di Microsoft: accesso fatto.")
        if self.headers.get("Authorization") != "Bearer " + TOKEN:
            return self.rispondi(401, {"error": "Accesso scaduto"})
        pagina = lambda righe: self.rispondi(200, {"total": len(righe), "data": righe})  # noqa: E731
        if p == "/api/currentUser": return self.rispondi(200, UTENTE)
        if p == "/api/ab/personal": return self.rispondi(200, {"guid": "personale-1", "name": "tecnico.prova", "rule": 3})
        if p == "/api/ab/settings": return self.rispondi(200, {"max_peer_one_ab": 0})
        if p == "/api/ab/shared/profiles":
            return pagina([{"guid": "fastmedia-clienti", "name": "Clienti Fastmedia", "owner": "Fastmedia", "note": "Tutti i PC di tutti i clienti.", "info": "", "rule": 1}])
        if p == "/api/ab/peers": return pagina(PC if "fastmedia-clienti" in self.path else [])
        if p.startswith("/api/ab/tags/"):
            return self.rispondi(200, [{"name": "Studio Prova", "color": 0xFFDD3621}, {"name": "Officina Prova", "color": 0xFF1565C0}]
                                 if "fastmedia-clienti" in p else [])
        if p in ("/api/users", "/api/peers", "/api/device-group/accessible"): return pagina([])
        return self.rispondi(200, None)

    do_GET = do_POST = do_PUT = do_DELETE = gestisci

    def log_message(self, *a):
        pass


ThreadingHTTPServer(("127.0.0.1", 8800), H).serve_forever()
