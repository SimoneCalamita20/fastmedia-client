"""Nomi dei file .msi per le prove: stessa scrittura di master/app/msi_unico.py della console. Sedi e chiavi inventate."""
import base64, hashlib, sys


def testo(host, chiave, api="", codice="", interna=False):
    segni, corpo = 1 | (16 if interna else 0), b""
    s = lambda t: bytes([len(t)]) + t.encode("ascii")  # noqa: E731
    def grezzi(t, n, alfabeto):
        try: b = base64.b64decode(t, altchars=alfabeto, validate=True)
        except ValueError: return None
        return b if len(b) == n and base64.b64encode(b, altchars=alfabeto).decode() == t else None
    k, c = grezzi(chiave, 32, b"+/"), grezzi(codice, 18, b"-_") if codice else None
    if k: segni |= 32
    corpo += (k or s(chiave)) + s(host)
    if api == "https://" + host: segni |= 128
    else: corpo += s(api)
    if c: segni |= 64
    corpo += c or s(codice)
    b = bytes([segni]) + corpo
    return base64.urlsafe_b64encode(b + hashlib.sha256(b).digest()[:4]).decode().rstrip("=")


def chiave(n): return base64.b64encode(hashlib.sha256(b"chiave finta " + n.encode()).digest()).decode()
def codice(n): return base64.urlsafe_b64encode(hashlib.sha256(b"codice finto " + n.encode()).digest()[:18]).decode()


def config(host, chiave, api):
    """Stringa di «--config», come config_string() della console."""
    import json
    j = json.dumps({"host": host, "relay": host, "api": api, "key": chiave}, separators=(",", ":"))
    return base64.b64encode(j.encode()).decode().translate(str.maketrans("+/", "-_"))[::-1]


def forme():
    """Tutte le forme che la console puo' scrivere: (host, chiave, api, codice, interna)."""
    h, k, c = "sede-a.prova.invalid", chiave("a"), codice("a")
    return [(h, k, "https://" + h, c, True), (h, k, "https://" + h, "", False),
            (h, k, "https://console.prova.invalid", "", True),        # MSI dei tecnici: l'API e' la console
            (h, k, "", c, False), ("192.0.2.10", k, "http://192.0.2.10:21114", c, False),   # sede senza API; sede in modo IP
            (h, k, "https://" + h + ":8443", c, True), (h, k, "https://" + h, "codice_di-16-car", False),
            (h, k, "https://" + h, "x" * 43, True), (h, "chiave_non-standard/+12345", "https://" + h, c, False)]


if __name__ == "__main__":
    if sys.argv[1:] == ["forme"]:
        for f in forme(): print(testo(*f) + " " + "|".join((f[0], f[2], f[1], f[3], str(f[4]), config(f[0], f[1], f[2]))))
        raise SystemExit
    h = lambda n: f"sede-{n}.prova.invalid"  # noqa: E731
    print("interna=" + testo(h("a"), chiave("a"), "https://" + h("a"), codice("a"), True))
    print("dedicata=" + testo(h("b"), chiave("b"), "https://" + h("b"), codice("b")))
    # la sede del comando generato dalla console di prova (prove/comando-spento.ps1): per le prove «comando dopo l'MSI»
    print("sede59=" + testo("sede59.prova.local", "K" * 43 + "=", "https://sede59.prova.local", "CODICEprova59abcdefgh"))
    # usata solo con FMSEDE: il suo testo non deve comparire da nessuna parte (nomi di file compresi)
    print("terza=" + testo(h("c"), chiave("c"), "https://" + h("c"), codice("c"))); print("chiaveC=" + chiave("c"))
    print("configA=" + config(h("a"), chiave("a"), "https://" + h("a")))
    print("solo=" + testo(h("a"), chiave("a"), "https://console.prova.invalid", "", True))   # tecnici: l'API e' la console
    print("finestra=" + testo(h("a"), chiave("a"), "http://127.0.0.1:8800"))   # prove/finestra.ps1: API = prove/api-finta.py
    print("chiaveA=" + chiave("a")); print("chiaveB=" + chiave("b")); print("chiaveX=" + chiave("x")); print("codiceA=" + codice("a"))
    # 3.0.6 (Decisione 88): server Fastmedia dentro l'MSI (msi/pacchetti.json), nome corto = solo il codice
    import json, os
    sf = json.load(open(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "msi", "pacchetti.json"), encoding="utf-8"))["server_fastmedia"]
    print("fmHost=" + sf["host"]); print("fmChiave=" + sf["chiave"]); print("fmApi=" + sf["api"]); print("fmConsole=" + sf["console"])
    print("fmConfig=" + config(sf["host"], sf["chiave"], sf["api"]))            # clienti
    print("fmConfigTecnici=" + config(sf["host"], sf["chiave"], sf["console"]))  # tecnici: API = console
    # lo stesso PC col nome lungo di oggi: deve dare esattamente la stessa sede del nome corto
    print("fmLunga=" + testo(sf["host"], sf["chiave"], sf["api"], codice("a"), True))
    print("codiceB=" + codice("b"))
