#!/usr/bin/env python3
"""Legge impostazioni.json e scrive le variabili per i passi della compilazione (GITHUB_ENV).

Prende il posto del server rdgen: tutto quello che rdgen mandava cifrato sta qui, in chiaro,
perché non c'è niente di segreto (la chiave della sede è quella pubblica).
"""
import base64
import json
import os
import re
import sys

QUI = os.path.dirname(os.path.abspath(__file__))
imp = json.load(open(os.path.join(QUI, "..", "impostazioni.json"), encoding="utf-8"))


def errore(msg):
    print(f"::error::{msg}")
    sys.exit(1)


nome = imp["nome"]
if not re.fullmatch(r"[A-Za-z][A-Za-z0-9]{2,40}", nome):
    errore("nome: solo lettere e numeri, senza spazi (decisione 60)")
versione = imp["versione_rustdesk"]
if not re.fullmatch(r"\d+\.\d+\.\d+", versione):
    errore("versione_rustdesk: serve un numero tipo 1.5.3")
server = imp["server"].strip()
chiave = imp["chiave"].strip()
api = imp["api"].strip()
if not re.fullmatch(r"[A-Za-z0-9.-]+", server):
    errore("server: solo il nome, senza http:// e senza porta")
if chiave and not re.fullmatch(r"[A-Za-z0-9+/]{43}=", chiave):
    errore("chiave: deve essere la chiave pubblica della sede (44 caratteri, finisce con =)")
if not chiave:
    errore("chiave: manca la chiave pubblica della sede in impostazioni.json")
if api and not re.fullmatch(r"https?://[A-Za-z0-9.:/-]+", api):
    errore("api: indirizzo tipo https://nome:porta")
for k in ("azienda", "sito", "pagina_download"):
    if any(c in imp[k] for c in "|'\"\\`$\n"):
        errore(f"{k}: caratteri non ammessi")

# custom_.txt: lo legge read_custom_client() di RustDesk (la verifica della firma la toglie allowCustom.py).
# app-name cambia APP_NAME a runtime: servizio, cartelle e file di configurazione prendono il nome nuovo.
# Lavoro 67: via la scritta «Alimentato da...» sopra il logo (la nota su RustDesk e i sorgenti sono in Informazioni, patches/fastmedia.py);
# la rubrica che si apre dopo «Accedi» e' quella dei clienti finche' il tecnico non ne sceglie un'altra (predefinito, non bloccato).
custom = {"app-name": nome, "default-settings": {"current-ab-name": imp["rubrica"]}, "override-settings": {"hide-powered-by-me": "Y"}}
custom_b64 = base64.b64encode(json.dumps(custom).encode("ascii")).decode("ascii")

valori = {
    "VERSION": versione,
    "appname": nome,
    "filename": nome,
    "compname": imp["azienda"],
    "urlLink": imp["sito"],
    "downloadLink": imp["pagina_download"],
    "server": server,
    "serverPort": "21116",
    "key": chiave,
    "apiServer": api or f"http://{server}:21114",
    "themeColor": imp.get("colore", ""),
    "themeSurfaceLight": imp.get("colore_chiaro", ""),
    "themeSurfaceDark": imp.get("colore_scuro", ""),
    "themeMeColor": "",
    "removeNewVersionNotif": "true" if imp.get("togli_avviso_nuova_versione") else "false",
    "custom": custom_b64,
}
dest = os.environ.get("GITHUB_ENV")
righe = "".join(f"{k}={v}\n" for k, v in valori.items())
if dest:
    with open(dest, "a", encoding="utf-8") as f:
        f.write(righe)
print(righe, end="")
