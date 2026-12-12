"""Nomi dei file .msi per le prove: stessa scrittura di master/app/msi_unico.py della console. Sedi e chiavi inventate."""
import base64, hashlib, sys


def testo(host, chiave, api="", codice="", interna=False):
    segni, corpo = 1 | (16 if interna else 0), b""
    s = lambda t: bytes([len(t)]) + t.encode("ascii")  # noqa: E731
    k = base64.b64decode(chiave); segni |= 32; corpo += k + s(host)
    if api == "https://" + host: segni |= 128
    else: corpo += s(api)
    if codice: segni |= 64; corpo += base64.urlsafe_b64decode(codice)
    else: corpo += s("")
    b = bytes([segni]) + corpo
    return base64.urlsafe_b64encode(b + hashlib.sha256(b).digest()[:4]).decode().rstrip("=")


def chiave(n): return base64.b64encode(hashlib.sha256(b"chiave finta " + n.encode()).digest()).decode()
def codice(n): return base64.urlsafe_b64encode(hashlib.sha256(b"codice finto " + n.encode()).digest()[:18]).decode()


def config(host, chiave, api):
    """Stringa di «--config», come config_string() della console."""
    import json
    j = json.dumps({"host": host, "relay": host, "api": api, "key": chiave}, separators=(",", ":"))
    return base64.b64encode(j.encode()).decode().translate(str.maketrans("+/", "-_"))[::-1]


if __name__ == "__main__":
    h = lambda n: f"sede-{n}.prova.invalid"  # noqa: E731
    print("interna=" + testo(h("a"), chiave("a"), "https://" + h("a"), codice("a"), True))
    print("dedicata=" + testo(h("b"), chiave("b"), "https://" + h("b"), codice("b")))
    print("configA=" + config(h("a"), chiave("a"), "https://" + h("a")))
    print("solo=" + testo(h("a"), chiave("a"), "https://" + h("a"), "", True))
    print("chiaveA=" + chiave("a")); print("chiaveB=" + chiave("b")); print("chiaveX=" + chiave("x")); print("codiceA=" + codice("a"))
