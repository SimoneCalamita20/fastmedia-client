# FastmediaAssistenza

Programma di assistenza remota di **Fastmedia srl** (Ancona). È **RustDesk** (© Purslane Tech Pte. Ltd., licenza
[AGPL-3.0](https://www.gnu.org/licenses/agpl-3.0.html)) compilato dal codice ufficiale, con nome, icona, logo, colori e
server predefinito di Fastmedia. Il marchio RustDesk resta dei suoi proprietari.

Questo repository contiene **solo** il modo di compilarlo: il codice è quello del tag ufficiale di
[rustdesk/rustdesk](https://github.com/rustdesk/rustdesk) indicato in `impostazioni.json`, e le modifiche sono tutte nei
passi di `.github/workflows/` e in `.github/patches/`. Il modo di compilare viene da
[rdgen](https://github.com/bryangerlach/rdgen) (GPL-3.0, vedi `LICENSE`), senza il suo server.

## Come si compila

1. Cambiare se serve `impostazioni.json` (nessun segreto: la chiave è quella **pubblica** della sede).
2. GitHub → Actions → **Windows** → *Run workflow* (oppure `gh workflow run windows.yml -R SimoneCalamita20/fastmedia-client`).
3. Dopo circa un'ora: `gh run download <numero> -R SimoneCalamita20/fastmedia-client` scarica
   `FastmediaAssistenza.exe`, `FastmediaAssistenza.msi` e `SHA256SUMS.txt`.

Il programma **non è firmato**: Windows mostra «Windows ha protetto il PC» → *Ulteriori informazioni* → *Esegui comunque*.

## Cosa cambia rispetto a RustDesk

- Nome interno `FastmediaAssistenza`: servizio di Windows, cartelle e file di configurazione hanno questo nome (un PC che
  passa da RustDesk a FastmediaAssistenza prende un ID nuovo, se non si copia la configurazione).
- Server predefinito della sede Fastmedia; come in RustDesk, il nome del file
  (`FastmediaAssistenza-licensed-<config>.exe`) e `--config` scelgono un altro server.
- Modifiche al codice in `.github/patches/fastmedia.py`: un solo collegamento «Assistenza Fastmedia» sul desktop e nel menu
  Start; «Installa» tiene server e API del nome del file anche se il programma non si è ancora registrato su un server; in
  Informazioni la nota «Basato su RustDesk, licenza AGPL-3.0» con l'indirizzo di questo repository.
- Niente scritta «Alimentato da…» sopra il logo; dopo «Accedi» si apre la rubrica «Clienti Fastmedia» (si può cambiare).
- `custom_.txt` (impostazioni del programma) letto senza firma, come in rdgen.
- Nessun avviso «nuova versione» di RustDesk: gli aggiornamenti li distribuisce Fastmedia.
- Colori, icona e logo Fastmedia; testo dell'installazione .msi nostro (`marchio/Licenza.rtf`).

## Firma (pronta, spenta)

Lavoro 84: nella costruzione degli MSI (`.github/workflows/msi.yml`) c'è il passo **«Firma (spenta)»**, scritto per
**Microsoft Artifact Signing** con [jsign](https://github.com/ebourg/jsign). Si accende quando Fastmedia ha il certificato
(Decisioni 91 e 93: dopo i primi clienti):
1. variabile del repository `FIRMA_ATTIVA` = `true`;
2. segreti `FIRMA_ENDPOINT` (es. `weu.codesigning.azure.net`), `FIRMA_ACCOUNT`, `FIRMA_PROFILO` e `FIRMA_TOKEN` (token di
   accesso di Azure; meglio un accesso OIDC con `azure/login`, da aggiungere allo stesso passo quando si accende).
Il passo non è mai stato provato con un certificato vero: la prima volta va guardato il giro.

## Release da GitHub

Lavoro 84: il workflow «MSI unico» lanciato a mano con `pubblica` = `msi-vX.Y.Z` (la versione di `msi/pacchetti.json`)
crea la release da solo, con i file già provati nello stesso giro, solo se tutte le prove passano.
