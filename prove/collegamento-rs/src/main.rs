// Lavoro 111: include .github/patches/collegamento.rs con intorno solo quello che in installer_shell.rs c'è già
// (stessi nomi), poi crea un collegamento e lo rilegge. Uso: collegamento <eseguibile> <id> [cartella]
//   senza cartella usa la cartella Desktop vera dell'utente (FOLDERID_Desktop, come il programma)
use anyhow::{anyhow, bail};
use std::path::{Path, PathBuf};
use windows::{
    core::{Interface, PCWSTR},
    Win32::{
        Foundation,
        System::Com,
        UI::Shell,
    },
};

type ResultType<T> = anyhow::Result<T>;
const SHORTCUT_ICON_INDEX: i32 = 0;

fn wide_string(s: &str) -> Vec<u16> {
    use std::os::windows::prelude::OsStrExt;
    std::ffi::OsStr::new(s).encode_wide().chain(Some(0)).collect()
}

fn get_known_folder(id: &windows::core::GUID) -> ResultType<PathBuf> {
    let value = unsafe { Shell::SHGetKnownFolderPath(id, Shell::KF_FLAG_DEFAULT, None) }?;
    let path = unsafe { value.to_string() };
    unsafe { Com::CoTaskMemFree(Some(value.0.cast())) };
    Ok(PathBuf::from(path?))
}

struct ShellComGuard;
impl Drop for ShellComGuard {
    fn drop(&mut self) {
        unsafe { Com::CoUninitialize() };
    }
}
fn initialize_shell_com() -> ResultType<Option<ShellComGuard>> {
    let result = unsafe { Com::CoInitializeEx(None, Com::COINIT_APARTMENTTHREADED | Com::COINIT_DISABLE_OLE1DDE) };
    if result == Foundation::RPC_E_CHANGED_MODE {
        return Ok(None);
    }
    if result.is_err() {
        bail!("Failed to initialize COM: HRESULT 0x{:08X}", result.0 as u32);
    }
    Ok(Some(ShellComGuard))
}

mod copia {
    use super::*;
    include!("../../../.github/patches/collegamento.rs");
}

fn main() -> ResultType<()> {
    let a: Vec<String> = std::env::args().collect();
    if a.len() < 3 {
        bail!("uso: collegamento <eseguibile> <id> [cartella]");
    }
    let (exe, id) = (&a[1], &a[2]);
    let filename = id.replace(':', "_");
    let args = format!("--connect {id}");
    let path = match a.get(3) {
        Some(d) => copia::save_connect_shortcut_in(Path::new(d), exe, &args, Some(exe), &filename)?,
        None => copia::save_connect_shortcut(exe, &args, Some(exe), &filename)?,
    };
    println!("{}", path.display());
    let _ = anyhow!("");
    Ok(())
}
