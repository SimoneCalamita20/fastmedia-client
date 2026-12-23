#!/usr/bin/env bash
# Costruisce i pacchetti MSI in ./uscita (Linux con Docker). Strumenti con versione fissa: stessi byte ovunque.
set -euo pipefail
QUI=$(cd "$(dirname "$0")" && pwd)
PROVE=; if [ "${1:-}" = "--prove" ]; then PROVE=1; shift; fi   # build di prova (console finta), mai da pubblicare
U=${1:-$QUI/uscita}; DOCKER=${DOCKER:-docker}; mkdir -p "$U"; U=$(cd "$U" && pwd)
SDK=mcr.microsoft.com/dotnet/sdk@sha256:1b955f179b02df4f0eb5fadedaa898cbe44d620a64aab52eec72c8e91d1355b5
T=$(mktemp -d "$U/lavoro.XXXX"); trap '$DOCKER run --rm -v "$U:/u" $SDK rm -rf "/u/$(basename "$T")" >/dev/null 2>&1 || true' EXIT
cp -r "$QUI/programma" "$QUI/fastmedia.ico" "$T/"; rm -rf "$T/programma/bin" "$T/programma/obj"
# 3.0.6: il server Fastmedia dentro l'MSI dev'essere quello del programma col marchio (impostazioni.json)
python3 - "$QUI/pacchetti.json" "$QUI/../impostazioni.json" <<'PY'
import json, sys
s, i = json.load(open(sys.argv[1]))["server_fastmedia"], json.load(open(sys.argv[2]))
if (s["host"], s["chiave"], s["api"], s["console"]) != (i["server"], i["chiave"], i["api"], i["pagina_download"]):
    raise SystemExit("server_fastmedia di pacchetti.json diverso da impostazioni.json")
PY
# il programma che installa (C#), compilato sempre nella stessa cartella /msi
$DOCKER run --rm -v "$T:/msi" -e DOTNET_CLI_TELEMETRY_OPTOUT=1 -e DOTNET_NOLOGO=1 "$SDK" \
  bash -c "cd /msi/programma && dotnet build -c Release ${PROVE:+-p:Prove=true} -o /msi/exe && chmod -R a+rwX /msi"
# programmi ufficiali, controllati con l'impronta
mkdir -p "$U/programmi"
python3 -c 'import json,sys; c=json.load(open(sys.argv[1])); [print(c[k]["file"], c[k]["sha256"], c[k]["da"]) for k in ("rustdesk","marchio")]' "$QUI/pacchetti.json" |
while read -r f h u; do
  echo "$h  $U/programmi/$f" | sha256sum -c --status 2>/dev/null || curl -fsSL -o "$U/programmi/$f" "$u"
  echo "$h  $U/programmi/$f" | sha256sum -c
done
cp "$T/exe/FastmediaInstalla.exe" "$U/FastmediaInstalla.exe"
# pacchetti con wixl e msitools di Debian 13 (altre versioni potrebbero dare byte diversi)
DEB=debian@sha256:3cda3ca472ce45507a5109c6a3907093e24d9ae67d55954c9a07a45665dafba2
$DOCKER run --rm -v "$QUI:/msi:ro" -v "$U:/u" -e FM_PROVE="${PROVE:-}" "$DEB" bash -c "apt-get update -qq && \
  DEBIAN_FRONTEND=noninteractive apt-get install -y -qq --no-install-recommends wixl msitools python3 python3-olefile >/dev/null 2>&1 && \
  python3 /msi/costruisci.py /u/programmi /u/FastmediaInstalla.exe /u && chown -R $(id -u):$(id -g) /u"
