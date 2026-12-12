#!/usr/bin/env python3
"""Scrive il manifesto winget (Fastmedia.Assistenza) per i pacchetti appena costruiti.
Uso: winget.py CARTELLA_USCITA   (quella di costruisci.sh; serve msiinfo)
Il pacchetto di winget e' lo stesso file di tutti, senza sede: GENERICO=1 installa solo il programma. La sede arriva dopo
(comando dell'accesso diretto, MSI della pagina download) o subito, da un terminale di amministratore: winget install Fastmedia.Assistenza --custom "FMSEDE=<testo della console>".
La richiesta a microsoft/winget-pkgs la manda una persona, dopo la release."""
import hashlib
import json
import os
import subprocess
import sys

QUI = os.path.dirname(os.path.abspath(__file__))
U = sys.argv[1]
conf = json.load(open(os.path.join(QUI, "pacchetti.json"), encoding="utf-8"))
V, FILE = conf["versione"], "Fastmedia-Assistenza.msi"
msi = os.path.join(U, FILE)
prop = dict(r.split("\t", 1) for r in subprocess.run(["msiinfo", "export", msi, "Property"], capture_output=True, text=True,
                                                    check=True).stdout.replace("\r", "").splitlines() if "\t" in r)
assert prop["ProductVersion"] == V
sha = hashlib.sha256(open(msi, "rb").read()).hexdigest().upper()
SITO = "https://github.com/SimoneCalamita20/fastmedia-client"
d = os.path.join(QUI, "..", "winget", "manifests", "f", "Fastmedia", "Assistenza", V)
os.makedirs(d, exist_ok=True)
testa = lambda tipo: f"# yaml-language-server: $schema=https://aka.ms/winget-manifest.{tipo}.1.9.0.schema.json\n\nPackageIdentifier: Fastmedia.Assistenza\nPackageVersion: {V}\n"  # noqa: E731
file = {
    "Fastmedia.Assistenza.yaml": testa("version") + "DefaultLocale: it-IT\nManifestType: version\nManifestVersion: 1.9.0\n",
    "Fastmedia.Assistenza.installer.yaml": testa("installer") + f"""InstallerType: msi
Scope: machine
InstallModes:
- interactive
- silent
- silentWithProgress
InstallerSwitches:
  Custom: GENERICO=1
UpgradeBehavior: install
ElevationRequirement: elevatesSelf
ProductCode: '{prop["ProductCode"]}'
AppsAndFeaturesEntries:
- DisplayName: {prop["ProductName"]}
  Publisher: Fastmedia srl
  DisplayVersion: {V}
  ProductCode: '{prop["ProductCode"]}'
  UpgradeCode: '{prop["UpgradeCode"]}'
Installers:
- Architecture: x64
  InstallerUrl: {SITO}/releases/download/msi-v{V}/{FILE}
  InstallerSha256: {sha}
ManifestType: installer
ManifestVersion: 1.9.0
""",
    "Fastmedia.Assistenza.locale.it-IT.yaml": testa("defaultLocale") + f"""PackageLocale: it-IT
Publisher: Fastmedia srl
PublisherUrl: https://www.fastmedia.it
PublisherSupportUrl: https://www.fastmedia.it
PackageName: Fastmedia Assistenza Remota
PackageUrl: {SITO}
License: AGPL-3.0
LicenseUrl: https://github.com/rustdesk/rustdesk/blob/master/LICENCE
ShortDescription: Assistenza remota di Fastmedia srl, basata sul programma open source RustDesk.
Description: |-
  Installa RustDesk (programma ufficiale) per ricevere assistenza remota dai tecnici di Fastmedia srl, Ancona.
  Installato da winget non e' collegato a nessun server Fastmedia e non attiva accessi: il collegamento si fa dopo, con le
  istruzioni di Fastmedia. E' un programma di controllo remoto: installalo solo se Fastmedia ti da' assistenza.
Tags:
- assistenza
- controllo-remoto
- remote-desktop
- rustdesk
ManifestType: defaultLocale
ManifestVersion: 1.9.0
""",
}
for n, t in file.items():
    open(os.path.join(d, n), "w", encoding="utf-8", newline="\n").write(t)
print(os.path.normpath(d), sha)
