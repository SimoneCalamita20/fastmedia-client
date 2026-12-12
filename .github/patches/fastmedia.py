#!/usr/bin/env python3
"""Modifiche di Fastmedia al codice di RustDesk 1.5.3 (lavoro 67), prima della compilazione. Uso: fastmedia.py [cartella di RustDesk]
Ogni pezzo da cambiare deve esserci esattamente una volta: se RustDesk lo sposta la compilazione si ferma qui."""
import os
import sys

RADICE = sys.argv[1] if len(sys.argv) > 1 else "."
NOME = "Assistenza Fastmedia"        # collegamento sul desktop e nel menu Start, uguale in tutti i nostri pacchetti
SORGENTI = "https://github.com/SimoneCalamita20/fastmedia-client"
MENU = r'%PROGRAMDATA%\\Microsoft\\Windows\\Start Menu\\Programs'


def cambia(file, coppie):
    p = os.path.join(RADICE, *file.split("/"))
    t = open(p, encoding="utf-8", newline="").read()
    crlf = "\r\n" in t   # sui runner Windows git scrive i file cosi'
    for vecchio, nuovo in coppie:
        if crlf:
            vecchio, nuovo = vecchio.replace("\n", "\r\n"), nuovo.replace("\n", "\r\n")
        if t.count(vecchio) != 1:
            sys.exit(f"::error::{file}: il pezzo da cambiare c'è {t.count(vecchio)} volte invece di una:\n{vecchio}")
        t = t.replace(vecchio, nuovo)
    open(p, "w", encoding="utf-8", newline="").write(t)
    print(f"{file}: {len(coppie)} modifiche")


cambia("src/platform/windows.rs", [
    # un collegamento solo sul desktop e uno solo nel menu Start, col nome nostro; «Disinstalla» resta in App installate
    ('''            "copy /Y \\"{}\\\\{}.lnk\\" \\"%PUBLIC%\\\\Desktop\\\\\\"",''',
     f'''            "copy /Y \\"{{}}\\\\{{}}.lnk\\" \\"%PUBLIC%\\\\Desktop\\\\{NOME}.lnk\\"",'''),
    ('''md \\"{start_menu}\\"
copy /Y \\"{tmp_path}\\\\{app_name}.lnk\\" \\"{start_menu}\\\\\\"
copy /Y \\"{tmp_path}\\\\Uninstall {app_name}.lnk\\" \\"{start_menu}\\\\\\"
''', f'''if exist \\"{{start_menu}}\\" rd /s /q \\"{{start_menu}}\\"
copy /Y \\"{{tmp_path}}\\\\{{app_name}}.lnk\\" \\"{MENU}\\\\{NOME}.lnk\\"
'''),
    # la disinstallazione (che gira anche prima di ogni aggiornamento) toglie i nomi nuovi e quelli di prima
    ('''    if exist \\"%PUBLIC%\\\\Desktop\\\\{app_name}.lnk\\" del /f /q \\"%PUBLIC%\\\\Desktop\\\\{app_name}.lnk\\"
''', f'''    if exist \\"%PUBLIC%\\\\Desktop\\\\{{app_name}}.lnk\\" del /f /q \\"%PUBLIC%\\\\Desktop\\\\{{app_name}}.lnk\\"
    if exist \\"%PUBLIC%\\\\Desktop\\\\{NOME}.lnk\\" del /f /q \\"%PUBLIC%\\\\Desktop\\\\{NOME}.lnk\\"
    if exist \\"{MENU}\\\\{NOME}.lnk\\" del /f /q \\"{MENU}\\\\{NOME}.lnk\\"
'''),
])

# «Installa» porta server e API del nome del file nelle impostazioni del servizio. RustDesk 1.5.3 saltava tutto se il programma non
# si era ancora registrato su un server (niente coppia di chiavi: PC senza rete, o «Installa» premuto subito): si salta solo l'ID.
cambia("src/core_main.rs", [
    ('''        log::info!("Empty source config, skipped");
        return;
    }
    if get_modified_time(&path) > get_modified_time(&Config::file())
''', '''        log::info!("Empty source config, skipped");
    } else if get_modified_time(&path) > get_modified_time(&Config::file())
'''),
])

# Informazioni: la nota «basato su RustDesk» e l'indirizzo dei sorgenti (AGPL-3.0). Il copyright di RustDesk resta dov'è.
cambia("flutter/lib/desktop/pages/desktop_setting_page.dart", [
    ('''              Container(
                decoration: const BoxDecoration(color: Color(0xFF2c8cff)),
                padding:
                    const EdgeInsets.symmetric(vertical: 24, horizontal: 8),
''', f'''              InkWell(
                  onTap: () {{
                    launchUrlString('{SORGENTI}');
                  }},
                  child: const Text(
                    'Basato su RustDesk, licenza AGPL-3.0. Codice sorgente: {SORGENTI.removeprefix("https://")}',
                    style: linkStyle,
                  ).marginSymmetric(vertical: 4.0)),
              Container(
                decoration: const BoxDecoration(color: Color(0xFF2c8cff)),
                padding:
                    const EdgeInsets.symmetric(vertical: 24, horizontal: 8),
'''),
])
