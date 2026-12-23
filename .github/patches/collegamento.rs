// Fastmedia, lavoro 111 (Decisione 118): «Crea collegamento sul desktop» senza script.
// RustDesk 1.5.5 scrive un file .vbs e lo lancia con cscript: se l'antivirus o Windows bloccano VBScript non succede niente
// e nessuno se ne accorge. Qui il collegamento lo crea Windows stesso (IShellLinkW + IPersistFile), nella cartella Desktop
// vera dell'utente (anche quando OneDrive la sposta). fastmedia.py incolla questo file in src/platform/windows/installer_shell.rs;
// prove/collegamento-rs lo compila da solo per provarlo su Windows in pochi minuti.
pub(super) fn save_connect_shortcut(
    target_path: &str,
    arguments: &str,
    icon_location: Option<&str>,
    filename: &str,
) -> ResultType<PathBuf> {
    let desktop = get_known_folder(&Shell::FOLDERID_Desktop)?;
    save_connect_shortcut_in(&desktop, target_path, arguments, icon_location, filename)
}

pub(super) fn save_connect_shortcut_in(
    folder: &Path,
    target_path: &str,
    arguments: &str,
    icon_location: Option<&str>,
    filename: &str,
) -> ResultType<PathBuf> {
    if target_path.is_empty() {
        bail!("Program path not found");
    }
    let path = folder.join(format!("{filename}.lnk"));
    let path_text = path
        .to_str()
        .ok_or_else(|| anyhow!("Desktop path is not valid Unicode: {:?}", path))?
        .to_owned();
    let _com = initialize_shell_com()?;
    let link: Shell::IShellLinkW =
        unsafe { Com::CoCreateInstance(&Shell::ShellLink, None, Com::CLSCTX_INPROC_SERVER) }?;
    let target_path = wide_string(target_path);
    unsafe { link.SetPath(PCWSTR(target_path.as_ptr())) }?;
    let arguments = wide_string(arguments);
    unsafe { link.SetArguments(PCWSTR(arguments.as_ptr())) }?;
    if let Some(icon_location) = icon_location {
        let icon_location = wide_string(icon_location);
        unsafe { link.SetIconLocation(PCWSTR(icon_location.as_ptr()), SHORTCUT_ICON_INDEX) }?;
    }
    let persist: Com::IPersistFile = link.cast()?;
    let path_wide = wide_string(&path_text);
    unsafe { persist.Save(PCWSTR(path_wide.as_ptr()), true) }?;
    if !path.is_file() {
        bail!("Windows did not write the shortcut: {}", path_text);
    }
    Ok(path)
}
