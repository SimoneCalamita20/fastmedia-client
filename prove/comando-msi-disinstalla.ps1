# Fastmedia Assistenza Remota - disinstallazione dall'MSI (non negli aggiornamenti). Gira come SYSTEM.
$log = Join-Path $env:windir "Temp\fastmedia-rustdesk.log"
function Scrivi($t) { $r = "$(Get-Date -Format s) [msi] $t"; try { Add-Content -LiteralPath $log -Value $r } catch {} }
Scrivi "Disinstallo"
try { Get-ScheduledTask -TaskName 'Fastmedia Assistenza - controllo giornaliero' -ErrorAction Stop | Unregister-ScheduledTask -Confirm:$false; Scrivi "tolto il controllo giornaliero" } catch {}
$exe = Join-Path $env:ProgramFiles "RustDesk\rustdesk.exe"
$segno = Join-Path $env:ProgramData "Fastmedia\rustdesk-da-msi.txt"
# si toglie RustDesk solo se l'ha installato questo MSI, e mai se e' stato installato col suo MSI ufficiale (lo farebbe con
# un secondo msiexec dentro la nostra transazione: errore 1618). Un RustDesk che il cliente aveva gia' resta.
$daMsiUfficiale = $false
try { $daMsiUfficiale = ((Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\RustDesk' -ErrorAction Stop).WindowsInstaller -eq 1) } catch {}
if ((Test-Path -LiteralPath $segno) -and -not $daMsiUfficiale -and (Test-Path -LiteralPath $exe)) {
  $p = Start-Process -FilePath $exe -ArgumentList "--uninstall" -PassThru
  $null = $p.WaitForExit(120000)
  Scrivi "RustDesk disinstallato"
} else { Scrivi "RustDesk lasciato (non installato da questo MSI)" }
Remove-Item -LiteralPath $segno -Force -ErrorAction SilentlyContinue
# lavoro 59: FastmediaAssistenza si toglie solo se l'ha installato questo MSI su un PC senza programmi di assistenza
# (se ha preso il posto di un RustDesk del cliente resta: come la Decisione 52)
$fmExe = Join-Path $env:ProgramFiles "FastmediaAssistenza\FastmediaAssistenza.exe"
$segnoFm = Join-Path $env:ProgramData "Fastmedia\fastmediaassistenza-da-msi.txt"
if ((Test-Path -LiteralPath $segnoFm) -and (Test-Path -LiteralPath $fmExe)) {
  $p = Start-Process -FilePath $fmExe -ArgumentList "--uninstall" -PassThru
  $null = $p.WaitForExit(120000)
  # «--uninstall» lancia la disinstallazione ed esce: il programma sparisce dopo (prima toglie la stampante remota)
  for ($i = 0; $i -lt 90 -and (Test-Path -LiteralPath $fmExe); $i++) { Start-Sleep -Seconds 2 }
  if (Test-Path -LiteralPath $fmExe) { Scrivi "FastmediaAssistenza: disinstallazione avviata, non ancora finita dopo 3 minuti" } else { Scrivi "FastmediaAssistenza disinstallato" }
  Remove-Item -LiteralPath (Join-Path $env:ProgramData "Fastmedia\programma-release.txt") -Force -ErrorAction SilentlyContinue
}
Remove-Item -LiteralPath $segnoFm -Force -ErrorAction SilentlyContinue
Remove-Item -LiteralPath (Join-Path $env:ProgramData "Fastmedia\configurazione-sede.txt") -Force -ErrorAction SilentlyContinue
# collegamenti Fastmedia (11/12/2026); l'icona sta nella cartella dell'MSI, che msiexec toglie da solo; quella che il
# comando dell'accesso diretto scarica in ProgramData si toglie qui
Remove-Item -LiteralPath (Join-Path $env:ProgramData "Fastmedia\fastmedia.ico") -Force -ErrorAction SilentlyContinue
foreach ($fmP in @((Join-Path $env:ProgramData "Microsoft\Windows\Start Menu\Programs\Fastmedia Assistenza.lnk"),
                   (Join-Path $env:PUBLIC "Desktop\Fastmedia Assistenza.lnk"), (Join-Path $env:ProgramData "Microsoft\Windows\Start Menu\Programs\Fastmedia Hub.url"))) {
  if ($fmP) { Remove-Item -LiteralPath $fmP -Force -ErrorAction SilentlyContinue }
}
exit 0
