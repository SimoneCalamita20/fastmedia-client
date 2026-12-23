#!/usr/bin/env python3
"""Modifiche di Fastmedia al codice di RustDesk (lavoro 67, dal 1.5.3; lavoro 111), prima della compilazione. Uso: fastmedia.py [cartella di RustDesk]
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

# Lavoro 111 (Decisione 118): «Crea collegamento sul desktop» senza VBScript. RustDesk scrive un .vbs e lo lancia con cscript:
# antivirus o Windows senza VBScript lo bloccano e il programma diceva lo stesso «Riuscito». Il collegamento ora lo crea Windows
# (collegamento.rs, incollato in installer_shell.rs); l'esito, buono o no, lo dice una finestra del programma.
COLLEGAMENTO = open(os.path.join(os.path.dirname(os.path.abspath(__file__)), "collegamento.rs"), encoding="utf-8").read()
cambia("src/platform/windows/installer_shell.rs", [
    ('''struct ShellComGuard;
''', COLLEGAMENTO + '''
struct ShellComGuard;
'''),
])
cambia("src/platform/windows.rs", [
    ('''pub fn create_shortcut(id: &str) -> ResultType<()> {
    if !crate::common::is_valid_untrusted_peer_id(id) {
        bail!("Invalid peer id for shortcut");
    }

    let exe = std::env::current_exe()?.to_str().unwrap_or("").to_owned();
    // https://github.com/rustdesk/rustdesk/issues/13735
    // Replace ':' with '_' for filename since ':' is not allowed in Windows filenames
    // https://github.com/rustdesk/hbb_common/blob/8b0e25867375ba9e6bff548acf44fe6d6ffa7c0e/src/config.rs#L1384
    let filename = id.replace(':', "_");
    let shortcut_icon_location = get_shortcut_icon_location("", &exe);
    let shortcut = write_vbs(
        format!(
            "
Set oWS = WScript.CreateObject(\\"WScript.Shell\\")
strDesktop = oWS.SpecialFolders(\\"Desktop\\")
Set objFSO = CreateObject(\\"Scripting.FileSystemObject\\")
sLinkFile = objFSO.BuildPath(strDesktop, \\"{filename}.lnk\\")
Set oLink = oWS.CreateShortcut(sLinkFile)
    oLink.TargetPath = \\"{exe}\\"
    oLink.Arguments = \\"--connect {id}\\"
    {shortcut_icon_location}
oLink.Save
        "
        ),
        "connect_shortcut",
    )?
    .to_str()
    .unwrap_or("")
    .to_owned();
    std::process::Command::new("cscript")
        .arg(&shortcut)
        .creation_flags(CREATE_NO_WINDOW)
        .output()?;
    allow_err!(std::fs::remove_file(shortcut));
    Ok(())
}
''', '''pub fn create_shortcut(id: &str) -> ResultType<()> {
    // Fastmedia, lavoro 111: niente VBScript e l'esito si vede sempre (prima un errore spariva e restava «Riuscito»)
    let res = create_connect_shortcut(id);
    let (text, error) = match &res {
        Ok(path) => {
            log::info!("Desktop shortcut created: {:?}", path);
            (format!("Collegamento creato sul desktop:\\n{}", path.display()), false)
        }
        Err(err) => {
            log::error!("Failed to create desktop shortcut for {}: {}", id, err);
            (
                format!("Non è stato possibile creare il collegamento sul desktop.\\n\\nMotivo: {}", err),
                true,
            )
        }
    };
    std::thread::spawn(move || shortcut_message_box(&text, error));
    res.map(|_| ())
}

fn create_connect_shortcut(id: &str) -> ResultType<PathBuf> {
    if !crate::common::is_valid_untrusted_peer_id(id) {
        bail!("Invalid peer id for shortcut");
    }

    let exe = std::env::current_exe()?.to_str().unwrap_or("").to_owned();
    // https://github.com/rustdesk/rustdesk/issues/13735
    // Replace ':' with '_' for filename since ':' is not allowed in Windows filenames
    // https://github.com/rustdesk/hbb_common/blob/8b0e25867375ba9e6bff548acf44fe6d6ffa7c0e/src/config.rs#L1384
    let filename = id.replace(':', "_");
    let icon = if exe.is_empty() { None } else { get_custom_icon("", &exe) };
    installer_shell::save_connect_shortcut(&exe, &format!("--connect {id}"), icon.as_deref(), &filename)
}

fn shortcut_message_box(text: &str, error: bool) {
    let text = wide_string(text);
    let caption = wide_string(&crate::get_app_name());
    let icon = if error { MB_ICONERROR } else { MB_ICONINFORMATION };
    unsafe {
        MessageBoxW(
            std::ptr::null_mut(),
            text.as_ptr(),
            caption.as_ptr(),
            MB_OK | icon | MB_SETFOREGROUND | MB_TOPMOST,
        )
    };
}
'''),
])
cambia("flutter/lib/common/widgets/peer_card.dart", [
    ('''        bind.mainCreateShortcut(id: id);
        showToast(translate('Successful'));
''', '''        // Fastmedia, lavoro 111: l'esito (riuscito o no) lo dice la finestra del programma
        bind.mainCreateShortcut(id: id);
'''),
])
