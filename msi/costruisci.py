#!/usr/bin/env python3
"""Costruisce i pacchetti MSI di Fastmedia Assistenza Remota (pacchetti.json), sempre uguali byte per byte.

Uso: costruisci.py CARTELLA_PROGRAMMI FastmediaInstalla.exe CARTELLA_USCITA
Servono wixl, msibuild e msiinfo (pacchetti wixl e msitools). In CARTELLA_PROGRAMMI ci sono gli .exe ufficiali: si
controlla la loro impronta. Riproducibile: identificativi ricavati da nomi e contenuto (mai a caso), date dei file e del
pacchetto fisse. La sede e' nel nome che la console da' al file quando lo si scarica; dalla 3.0.6 il server Fastmedia sta in
FastmediaInstalla.exe (Sede.cs, controllato qui con pacchetti.json) e per lui nel nome basta il codice.
"""
import hashlib
import json
import os
import shutil
import subprocess
import sys
import tempfile
import uuid
from xml.sax.saxutils import escape

QUI = os.path.dirname(os.path.abspath(__file__))
DATA = 1704067200   # 01/01/2024: data fissa dei file nel pacchetto
SPAZIO = uuid.UUID("0b1f6f0e-2f53-4d0c-9a53-6a7d1e0c9b61")
PROVE = os.environ.get("FM_PROVE") == "1"   # build di prova (con la console finta), mai da pubblicare
# scritte che possono stare solo nella build di prova, mai in un file da pubblicare (ASCII e UTF-16 del programma .NET)
PAROLE_DI_PROVA = ["FMCONSOLE", "--console", r"127\.0\.0\.1", "FASTMEDIA_PROVE_CONSOLE_LOCALE"]
# 3.0.7 (lavoro 81): cartella dei file dell'MSI in Program Files. Prima era «Fastmedia Assistenza», quasi uguale a quella del
# programma (FastmediaAssistenza, che non cambia). Comincia con «Fastmedia» per l'esclusione degli antivirus (Fastmedia*).
# Aggiornando da una versione di prima Windows Installer toglie i file della cartella vecchia ma non sempre la cartella: il
# «--tray» avviato dall'installazione di allora la tiene come cartella di lavoro. La toglie FastmediaInstalla.exe se e' vuota
# (in uso: al prossimo riavvio), e dalla 3.0.7 quello che lancia lavora da System32. Dopo l'installazione nessuno usa la
# cartella dell'MSI (l'attivita' del controllo giornaliero lancia giro.ps1 nella cartella di SYSTEM).
CARTELLA = "Fastmedia Installazione"
# Testo del blocco FmSoloAdmin (Decisione 91): le due strade per chi e' amministratore. Solo ASCII, niente apostrofi (la riga
# dell'MSI e' fra apici) e al massimo 255 caratteri (colonna Target della tabella CustomAction).
TESTO_SOLO_ADMIN = ("Fastmedia Assistenza risulta installato. Per reinstallarlo: toglilo da Impostazioni > App installate e "
                    "riapri questo file, oppure apri PowerShell come amministratore e lancia msiexec /i con il percorso "
                    "completo del file. Il computer resta com era.")
assert len(TESTO_SOLO_ADMIN) <= 255 and TESTO_SOLO_ADMIN.isascii() and "'" not in TESTO_SOLO_ADMIN


def senza_console_di_prova(f):
    """Nelle build da pubblicare controlla che la console finta non sia finita nel file; nelle build di prova non controlla."""
    if PROVE:
        return
    dati = open(f, "rb").read()
    trovate = [m for m in PAROLE_DI_PROVA if m.encode() in dati or m.encode("utf-16-le") in dati]
    if trovate:
        raise SystemExit(f"{os.path.basename(f)}: il file da pubblicare contiene la console di prova ({', '.join(trovate)})")


def guid(*pezzi):
    return str(uuid.uuid5(SPAZIO, "|".join(pezzi))).upper()


def sha(f):
    return hashlib.sha256(open(f, "rb").read()).hexdigest()


def wxs(nome_file, p, prog, ver, contenuto):
    tecnici = bool(p.get("tecnici"))
    x = lambda t: escape(t, {'"': "&quot;"})  # noqa: E731
    marchio = p["programma"] == "marchio"
    apri = r"FastmediaAssistenza\FastmediaAssistenza.exe" if marchio else r"RustDesk\rustdesk.exe"
    # GENERICO non entra piu' nella riga di comando: un'azione type 51 (FmGen) mette una proprieta' PRIVATA a "1" solo se
    # GENERICO vale esattamente "1", quindi niente che chi installa possa scrivere finisce fra gli argomenti di SYSTEM.
    # La console finta (--console) c'e' solo nelle build di prova (FM_PROVE=1), mai in quelle da pubblicare.
    arg = (f'installa --programma "{prog["file"]}" --impronta {prog["sha256"]} --versione {prog["versione"]} '
           + (f'--release {prog["release"]} ' if marchio else "") + ("--variante tecnici " if tecnici else "")
           + '--generico "[FmGen]" '
           + ('--console "[FMCONSOLE]" ' if PROVE else "")
           + '--sede "[FMSEDE]" --msi "[OriginalDatabase]"')
    dis = "disinstalla" + (" --variante tecnici" if tecnici else "")
    c = lambda i, f, corto: (f'<Component Id="{i}" Guid="{guid("file", f)}" Win64="yes"><File Id="F{i}" Source="{f}" '  # noqa: E731
                             f'Name="{corto}|{f}" KeyPath="yes"/></Component>')
    return f'''<?xml version="1.0" encoding="utf-8"?>
<Wix xmlns="http://schemas.microsoft.com/wix/2006/wi">
  <Product Id="{guid("prodotto", nome_file, ver, contenuto)}" Name="{x(p["nome"])}" Language="1040" Codepage="1252" Version="{ver}" Manufacturer="Fastmedia srl" UpgradeCode="{p["upgrade"]}">
    <Package InstallerVersion="500" Compressed="yes" InstallScope="perMachine" SummaryCodepage="1252" Description="{x(p["nome"])}"/>
    <MajorUpgrade AllowSameVersionUpgrades="yes" DowngradeErrorMessage="Sul computer c'e' gia' una versione piu' nuova di Fastmedia Assistenza Remota."/>
    <Media Id="1" Cabinet="fm.cab" EmbedCab="yes"/>
    <!-- i file si ricopiano sempre: se no Windows, trovando lo stesso FastmediaInstalla.exe del pacchetto di prima, decide di non
         copiarlo, poi toglie il pacchetto di prima e il file non c'e' piu' (errore 2753) -->
    <Property Id="REINSTALLMODE" Value="amus"/>
    <!-- AdminUser vero solo per un vero amministratore (non per una riparazione elevata chiesta da un utente normale) -->
    <Property Id="MSIUSEREALADMINDETECTION" Value="1"/>
    <Property Id="ARPNOMODIFY" Value="1"/>
    <!-- nei registri di msiexec il valore diventa asterischi: contiene il codice dell'accesso diretto -->
    <Property Id="MsiHiddenProperties" Value="FMSEDE"/>
    <Property Id="ARPCONTACT" Value="Fastmedia srl - 071-2901106"/>
    <Property Id="ARPURLINFOABOUT" Value="https://www.fastmedia.it"/>
    <Directory Id="TARGETDIR" Name="SourceDir">
      <Directory Id="ProgramMenuFolder"/>
      <Directory Id="ProgramFiles64Folder">
        <Directory Id="INSTALLDIR" Name="FMINSTAL|{CARTELLA}">
          {c("Programma", prog["file"], "FMASSIST.EXE" if marchio else "RUSTDESK.EXE")}
          {c("Installa", "FastmediaInstalla.exe", "FMINST.EXE")}
          {c("Icona", "fastmedia.ico", "FASTMED.ICO")}
        </Directory>
      </Directory>
    </Directory>
    <Feature Id="Tutto" Level="1"><ComponentRef Id="Programma"/><ComponentRef Id="Installa"/><ComponentRef Id="Icona"/></Feature>
    <CustomAction Id="FmInstalla" FileKey="FInstalla" ExeCommand="{x(arg)}" Execute="deferred" Impersonate="no" Return="check"/>
    <CustomAction Id="FmDisinstalla" FileKey="FInstalla" ExeCommand="{dis}" Execute="deferred" Impersonate="no" Return="ignore"/>
    <CustomAction Id="FmGen" Property="FmGen" Value="1"/>
    <CustomAction Id="FmEx" Property="FMEXPLORER" Value="[WindowsFolder]explorer.exe"/>
    <CustomAction Id="FmApri" Property="FMEXPLORER" ExeCommand="&quot;[ProgramFiles64Folder]{apri}&quot;" Execute="immediate" Return="asyncNoWait"/>
    <InstallExecuteSequence>
      <!-- numeri scritti a mano: con Before/After wixl sceglie a caso fra piu' posti validi, quindi cambiano le impronte e
           FmDisinstalla puo' finire dopo RemoveFiles (3500), quando il programma che deve lanciare non c'e' piu' -->
      <Custom Action="FmEx" Sequence="1402"/>
      <Custom Action="FmDisinstalla" Sequence="1801">REMOVE="ALL" AND NOT UPGRADINGPRODUCTCODE</Custom>
      <Custom Action="FmGen" Sequence="4001">GENERICO="1"</Custom>
      <Custom Action="FmInstalla" Sequence="4002">NOT REMOVE</Custom>
      <Custom Action="FmApri" Sequence="6601">NOT REMOVE AND UILevel &gt; 3</Custom>
    </InstallExecuteSequence>
  </Product>
</Wix>
'''


def riga(tab, **campi):
    """Una riga in una tabella dell'MSI (le tabelle ci sono gia', vuote: le crea wixl). Solo lettere ASCII."""
    v = lambda x: str(x) if isinstance(x, int) else "'" + x + "'"  # noqa: E731
    return (f"INSERT INTO `{tab}` (" + ", ".join(f"`{k}`" for k in campi) + ") VALUES (" + ", ".join(v(x) for x in campi.values()) + ")")


def tabelle_ordinate(msi):
    """Ferma la costruzione se una tabella non ha le righe in ordine di chiave (il numero della stringa nel pool).
    msibuild puo' dare a una stringa nuova un numero rimasto libero e scrivere le righe fuori ordine: msiinfo e Wine non se
    ne accorgono, Windows Installer si ferma in FileCost con l'errore 2211."""
    import struct
    import olefile
    lettere = "0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz._"

    def nome(s):
        o = ""
        for c in map(ord, s):
            if 0x3800 <= c < 0x4800:
                o += lettere[(c - 0x3800) & 63] + lettere[(c - 0x3800) >> 6]
            else:
                o += lettere[c - 0x4800] if 0x4800 <= c < 0x4840 else "!" if c == 0x4840 else chr(c)
        return o

    ole = olefile.OleFileIO(msi)
    dati = {nome(e[-1]): ole.openstream(e).read() for e in ole.listdir()}
    ole.close()
    pool, testo = dati["!_StringPool"], dati["!_StringData"]
    assert not pool[3] & 0x80, "numeri delle stringhe a 3 byte: non previsto"
    stringhe, pos, k, i = {}, 0, 4, 1
    while k < len(pool):   # ogni voce: lunghezza, riferimenti
        lung, rif = struct.unpack_from("<HH", pool, k)
        if rif and not lung:   # stringa lunga: la lunghezza e' nella voce dopo
            k += 4
            lung = struct.unpack_from("<I", pool, k)[0]
        stringhe[i] = testo[pos:pos + lung].decode("cp1252")
        pos, k, i = pos + lung, k + 4, i + 1
    assert pos == len(testo), "pool delle stringhe non letto bene"

    def righe(d, largh):
        n, o, col = len(d) // sum(largh), 0, []
        assert n * sum(largh) == len(d), "tabella con una lunghezza non attesa"
        for x in largh:
            col.append(struct.unpack_from(f"<{n}{'H' if x == 2 else 'I'}", d, o))
            o += x * n
        return list(zip(*col))

    colonne = {}
    for tab, num, _, tipo in righe(dati["!_Columns"], [2] * 4):
        colonne.setdefault(stringhe[tab], []).append((num & 0x7FFF, tipo & 0x7FFF))
    viste = 0
    for tab, col in colonne.items():
        if "!" + tab not in dati or tab == "Upgrade":
            continue   # tabella vuota; Upgrade la scrive cosi' wixl (noi non la tocchiamo) e Windows la accetta
        tipi = [t for _, t in sorted(col)]
        # testo e flussi 2 byte, interi 2 o 4
        largh = [2 if t & 0x800 or t & 0xFF != 4 else 4 for t in tipi]
        chiavi = [j for j, t in enumerate(tipi) if t & 0x2000]
        val = [tuple(r[j] for j in chiavi) for r in righe(dati["!" + tab], largh)]
        viste += 1
        if not chiavi or any(a >= b for a, b in zip(val, val[1:])):
            raise SystemExit(f"{os.path.basename(msi)}: righe fuori ordine nella tabella {tab}: {val}")
    assert viste > 5, "tabelle non lette"


def uguale_sempre(msi, pacchetto_id):
    """Date fisse nel riepilogo del pacchetto e nelle cartelle del contenitore OLE; identificativo del pacchetto fisso."""
    b = bytearray(open(msi, "rb").read())
    import struct
    ft = struct.pack("<Q", (DATA + 11644473600) * 10**7)
    sett = 1 << struct.unpack_from("<H", b, 30)[0]
    fat, n = [], struct.unpack_from("<I", b, 44)[0]
    difat = list(struct.unpack_from("<109I", b, 76))
    s = struct.unpack_from("<I", b, 68)[0]
    while s < 0xFFFFFFFC:
        blocco = struct.unpack_from(f"<{sett // 4}I", b, (s + 1) * sett)
        difat += blocco[:-1]
        s = blocco[-1]
    for s in difat[:n]:
        fat += struct.unpack_from(f"<{sett // 4}I", b, (s + 1) * sett)
    s = struct.unpack_from("<I", b, 48)[0]
    while s < 0xFFFFFFFC:   # cartelle: data di creazione e di modifica
        for o in range((s + 1) * sett, (s + 2) * sett, 128):
            b[o + 100:o + 116] = bytes(16)
        s = fat[s]
    i = b.find(bytes.fromhex("e0859ff2f94f6810ab9108002b27b3d9"))   # riepilogo: proprieta' 12 (creato), 13 (salvato), 11 (stampato)
    assert i > 0, "riepilogo non trovato"
    base = i - 28
    sez = base + struct.unpack_from("<I", b, i + 16)[0]
    visti = set()
    for k in range(struct.unpack_from("<I", b, sez + 4)[0]):
        pid, off = struct.unpack_from("<II", b, sez + 8 + 8 * k)
        tipo = struct.unpack_from("<I", b, sez + off)[0]
        if tipo == 64:
            b[sez + off + 4:sez + off + 12] = ft
        elif pid == 9:
            lung = struct.unpack_from("<I", b, sez + off + 4)[0]
            v = ("{" + pacchetto_id + "}").encode()
            assert tipo == 30 and lung == len(v) + 1, "identificativo del pacchetto non atteso"
            b[sez + off + 8:sez + off + 8 + len(v)] = v
            visti.add(9)
    assert 9 in visti, "identificativo del pacchetto non trovato"
    open(msi, "wb").write(b)


def server_fastmedia(conf):
    """3.0.6 (Decisione 88): il server Fastmedia scritto in FastmediaInstalla.exe (Sede.cs) dev'essere quello di pacchetti.json
    (e quindi della console, msi_unico.json). Se no ci si ferma: un nome corto collegherebbe i PC a un server sbagliato."""
    import re
    sf = conf.get("server_fastmedia") or {}
    cs = open(os.path.join(QUI, "programma", "Sede.cs"), encoding="utf-8").read()
    for chiave, costante in (("host", "FM_HOST"), ("chiave", "FM_CHIAVE"), ("api", "FM_API"), ("console", "FM_CONSOLE")):
        m = re.search(costante + r' = "([^"]*)"', cs)
        if not m or not sf.get(chiave) or m.group(1) != sf[chiave]:
            raise SystemExit(f"server Fastmedia: {costante} di Sede.cs diverso da pacchetti.json ({chiave})")


def costruisci(programmi, installa, uscita):
    conf = json.load(open(os.path.join(QUI, "pacchetti.json"), encoding="utf-8"))
    ver = conf["versione"]
    server_fastmedia(conf)
    os.makedirs(uscita, exist_ok=True)
    senza_console_di_prova(installa)   # il programma da pubblicare non deve avere dentro la console di prova
    righe = []
    for nome_file, p in conf["pacchetti"].items():
        prog = conf[p["programma"]]
        exe = os.path.join(programmi, prog["file"])
        if sha(exe) != prog["sha256"]:
            raise SystemExit(f"{prog['file']}: impronta diversa da pacchetti.json")
        contenuto = hashlib.sha256((prog["sha256"] + sha(installa) + sha(__file__) + json.dumps(p, sort_keys=True)).encode()).hexdigest()
        with tempfile.TemporaryDirectory(dir=uscita) as t:
            for da, a in ((exe, prog["file"]), (installa, "FastmediaInstalla.exe"), (os.path.join(QUI, "fastmedia.ico"), "fastmedia.ico")):
                shutil.copyfile(da, os.path.join(t, a))
                os.chmod(os.path.join(t, a), 0o644)
                os.utime(os.path.join(t, a), (DATA, DATA))
            open(os.path.join(t, "fm.wxs"), "w", encoding="utf-8").write(wxs(nome_file, p, prog, ver, contenuto))
            env = dict(os.environ, TZ="UTC", LC_ALL="C.UTF-8")
            subprocess.run(["wixl", "-a", "x64", "-o", "fm.msi", "fm.wxs"], cwd=t, env=env, check=True)
            msi = os.path.join(t, "fm.msi")
            sql = []
            if not p.get("tecnici"):   # collegamento «Fastmedia Hub» nel menu Start: lo mette e lo toglie Windows Installer
                # prima di tutto il resto: vedi tabelle_ordinate()
                sql += [riga("IniFile", IniFile="Hub" + k, FileName="FMHUB.URL|Fastmedia Hub.url", DirProperty="ProgramMenuFolder",
                             Section="InternetShortcut", Key=k, Value=v, Action=0, Component_="Icona")
                        for k, v in (("URL", "https://hub.fastmedia.it/"), ("IconFile", "[#FIcona]"), ("IconIndex", "0"))]
            sql += [
                # Nessuna proprieta' di chi installa passa all'azione di SYSTEM: GENERICO non e' piu' qui (lo legge solo la
                # condizione di FmGen), FMSEDE e FMCONSOLE nemmeno. Restano le WIX_* che mette l'installer stesso. Cosi' chi
                # ripara o reinstalla senza essere amministratore non puo' scegliere ne' la sede ne' la console di SYSTEM.
                "UPDATE `Property` SET `Value` = 'WIX_DOWNGRADE_DETECTED;WIX_SAME_VERSION_UPGRADE_DETECTED;"
                "WIX_UPGRADE_DETECTED' WHERE `Property` = 'SecureCustomProperties'",
                # la versione di prima si toglie dentro la transazione: se quella nuova si ferma, Windows la rimette
                "UPDATE `InstallExecuteSequence` SET `Sequence` = 1501 WHERE `Action` = 'RemoveExistingProducts'",
                # Riparazione o reinstallazione chiesta da chi NON e' amministratore: ci si ferma subito (type 19), prima di
                # InstallInitialize, quindi niente gira come SYSTEM su sua richiesta e il PC resta com'e'. Prima installazione
                # (Installed vuoto) e disinstallazione (REMOVE) passano; un vero amministratore passa (AdminUser).
                # 3.0.7 (Decisione 91, lavoro 81): il testo spiega le due strade a chi e' amministratore (col doppio clic Windows
                # non chiede il «Si'» per un programma gia' installato). Solo ASCII e niente apostrofi (la riga e' fra apici).
                riga("CustomAction", Action="FmSoloAdmin", Type=19,
                     Target=TESTO_SOLO_ADMIN),
                # 3090 + 8192: la riga di comando di FmInstalla (con FMSEDE e il nome del file) non si scrive nei registri
                "UPDATE `CustomAction` SET `Type` = 11282 WHERE `Action` = 'FmInstalla'",
                riga("InstallExecuteSequence", Action="FmSoloAdmin", Condition="Installed AND NOT REMOVE AND NOT AdminUser", Sequence=1498)]
            # quello che si legge nella finestra mentre lavora, e al posto dell'errore 1722 «problema con questo pacchetto»
            sql += [riga("ActionText", Action="FmInstalla", Description="Installo il programma di assistenza e lo collego a Fastmedia: ci vuole qualche minuto"),
                    riga("ActionText", Action="FmDisinstalla", Description="Tolgo il programma di assistenza"),
                    riga("Error", Error=1722, Message="Installazione fermata: il computer resta com era prima. Il motivo si legge in fondo al file "
                         "C:\\Windows\\Temp\\fastmedia-rustdesk.log. Per aiuto: Fastmedia, 071-2901106.")]
            if not p.get("tecnici"):
                sql += [riga("InstallExecuteSequence", Action="RemoveIniValues", Sequence=3100),
                        riga("InstallExecuteSequence", Action="WriteIniValues", Sequence=4100)]
            for q in sql:
                subprocess.run(["msibuild", msi, "-q", q], check=True, env=env)
            tabelle_ordinate(msi)
            uguale_sempre(msi, guid("pacchetto", nome_file, ver, contenuto))
            senza_console_di_prova(msi)   # anche l'MSI da pubblicare: niente --console / FMCONSOLE / console locale
            os.replace(msi, os.path.join(uscita, nome_file))
        righe.append(f"{sha(os.path.join(uscita, nome_file))}  {nome_file}")
    open(os.path.join(uscita, "SHA256SUMS.txt"), "w").write("\n".join(righe) + "\n")
    print("\n".join(righe))


if __name__ == "__main__":
    if len(sys.argv) != 4:
        raise SystemExit(__doc__)
    costruisci(*sys.argv[1:])
