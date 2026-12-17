# Lavoro 90 della console: esplorazione su Windows (dati inventati, nessun server vero). Cosa lascia RustDesk 1.5.5 per l'avvio
# automatico, cosa fa «--get-id» col servizio disattivato (da SYSTEM), se la configurazione copiata da FastmediaAssistenza a
# RustDesk tiene ID e server, e se «--uninstall» toglie un RustDesk fermo e disattivato.
$ErrorActionPreference = "Continue"; $ProgressPreference = "SilentlyContinue"
$rdExe = Join-Path $env:ProgramFiles "RustDesk\rustdesk.exe"; $fmExe = Join-Path $env:ProgramFiles "FastmediaAssistenza\FastmediaAssistenza.exe"
$svcCfg = "$env:windir\ServiceProfiles\LocalService\AppData\Roaming"; $sysCfg = "$env:windir\System32\config\systemprofile\AppData\Roaming"
function Sys($testo) {
  # un pezzo di PowerShell lanciato come SYSTEM (come Atera e il controllo giornaliero); restituisce l'uscita
  Set-Content "$PWD\sys.ps1" $testo; Remove-Item "$PWD\sys-out.txt" -EA SilentlyContinue
  Set-Content "$PWD\sys-lancia.ps1" "& '$PWD\sys.ps1' *>&1 | ForEach-Object { `"`$_`" } | Set-Content '$PWD\sys-out.txt'"
  $x = New-ScheduledTaskAction -Execute powershell.exe -Argument "-NoProfile -NonInteractive -ExecutionPolicy Bypass -File `"$PWD\sys-lancia.ps1`""
  Register-ScheduledTask -TaskName esplora90 -Action $x -User SYSTEM -RunLevel Highest -Force | Out-Null; Start-ScheduledTask esplora90
  Start-Sleep 2; for ($i = 0; $i -lt 200; $i++) { if ((Get-ScheduledTask esplora90).State -eq "Ready") { break }; Start-Sleep 2 }
  return (@(Get-Content "$PWD\sys-out.txt" -EA SilentlyContinue) -join " | ")
}
function Stato($n) { $s = Get-Service $n -EA SilentlyContinue; if ($s) { "$($s.Status)/$($s.StartType)" } else { "assente" } }
function Avvio {
  Write-Host "--- avvio automatico"
  foreach ($d in "$env:ProgramData\Microsoft\Windows\Start Menu\Programs\Startup", "$env:APPDATA\Microsoft\Windows\Start Menu\Programs\Startup") {
    Get-ChildItem $d -EA SilentlyContinue | ForEach-Object { $l = (New-Object -ComObject WScript.Shell).CreateShortcut($_.FullName); Write-Host "  $($_.FullName) -> $($l.TargetPath) $($l.Arguments)" } }
  foreach ($k in "HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Run", "HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Run", "HKCU:\SOFTWARE\Microsoft\Windows\CurrentVersion\Run") {
    $p = Get-ItemProperty $k -EA SilentlyContinue; if ($p) { $p.PSObject.Properties | Where-Object { $_.Name -notlike 'PS*' } | ForEach-Object { Write-Host "  $k : $($_.Name) = $($_.Value)" } } }
  Get-ScheduledTask | Where-Object { "$($_.Actions.Execute) $($_.TaskName)" -match 'rustdesk|Fastmedia' } | ForEach-Object { Write-Host "  attivita': $($_.TaskName) -> $($_.Actions.Execute) $($_.Actions.Arguments)" }
  Get-CimInstance Win32_Process | Where-Object { $_.Name -match 'rustdesk|Fastmedia' } | ForEach-Object { Write-Host "  processo: $($_.Name) $($_.CommandLine)" }
  Get-ChildItem "$env:ProgramData\Microsoft\Windows\Start Menu\Programs", "$env:PUBLIC\Desktop" -Recurse -Filter *.lnk -EA SilentlyContinue | Where-Object { $_.Name -match 'RustDesk|Fastmedia' } | ForEach-Object { Write-Host "  collegamento: $($_.FullName)" }
}
function Cfg($app) { foreach ($r in $svcCfg, $sysCfg) { $d = Join-Path $r "$app\config"; Get-ChildItem $d -EA SilentlyContinue | ForEach-Object { $t = Get-Content $_.FullName -Raw; $id = [regex]::Match($t, "(?m)^id\s*=\s*'([^']*)'").Groups[1].Value; $srv = [regex]::Match($t, "(?m)custom-rendezvous-server\s*=\s*'([^']*)'").Groups[1].Value; $pw = [regex]::Match($t, "(?m)^password\s*=\s*'([^']*)'").Groups[1].Value; Write-Host "  $($_.FullName) id=$id server=$srv pw=$($pw.Length) $($_.LastWriteTime.ToString('HH:mm:ss'))" } } }

Write-Host "===== 1. RustDesk 1.5.5 installato"
Invoke-WebRequest "https://github.com/rustdesk/rustdesk/releases/download/1.5.5/rustdesk-1.5.5-x86_64.exe" -OutFile rd.exe -UseBasicParsing
$p = Start-Process -FilePath (Resolve-Path rd.exe) -ArgumentList "--silent-install" -PassThru
for ($i = 0; $i -lt 90; $i++) { Start-Sleep 2; if ($p.HasExited -and (Test-Path $rdExe) -and (Get-Service RustDesk -EA SilentlyContinue) -and -not @(Get-CimInstance Win32_Process | Where-Object { "$($_.CommandLine)" -match '--silent-install' }).Count) { break } }
Start-Sleep 10
Avvio
$cfg = "host=sede90.prova.invalid,key=Q2hpYXZlRGlQcm92YUZpbnRhOTA5MDkwOTA5MDkwOTA5MA=="
Write-Host "id (SYSTEM): $(Sys "& '$rdExe' --get-id")"
Write-Host "config (SYSTEM): $(Sys "& '$rdExe' --config '$cfg'")"
Start-Sleep 3
Write-Host "password (SYSTEM): $(Sys "& '$rdExe' --password Prova90PasswordUno")"
Cfg RustDesk

Write-Host "===== 2. RustDesk fermo e disattivato: --get-id, --config, --password da SYSTEM"
Stop-Service RustDesk -Force; Set-Service RustDesk -StartupType Disabled; Get-Process rustdesk -EA SilentlyContinue | Stop-Process -Force; Start-Sleep 3
Write-Host "stato $(Stato RustDesk)"
Write-Host "id (SYSTEM, fermo): $(Sys "Measure-Command { `$x = & '$rdExe' --get-id | Out-String } | ForEach-Object { 'secondi ' + [int]`$_.TotalSeconds }; `$x")"
Write-Host "id (amministratore, fermo): $(& $rdExe --get-id | Out-String)"
Write-Host "password (SYSTEM, fermo): $(Sys "& '$rdExe' --password Prova90PasswordDue")"
Cfg RustDesk
Avvio

Write-Host "===== 3. FastmediaAssistenza con la configurazione di RustDesk (come il comando), poi ritorno"
foreach ($r in $svcCfg, $sysCfg) { $da = Join-Path $r "RustDesk\config"; $a = Join-Path $r "FastmediaAssistenza\config"; if (Test-Path $da) { New-Item -ItemType Directory -Force $a | Out-Null; Get-ChildItem $da -File | Where-Object { $_.Name -like 'RustDesk*' } | ForEach-Object { Copy-Item $_.FullName (Join-Path $a ($_.Name -replace '^RustDesk', 'FastmediaAssistenza')) -Force } } }
Invoke-WebRequest "https://github.com/SimoneCalamita20/fastmedia-client/releases/download/v1.5.5-fm4/FastmediaAssistenza.exe" -OutFile fm.exe -UseBasicParsing
$p = Start-Process -FilePath (Resolve-Path fm.exe) -ArgumentList "--silent-install" -PassThru
for ($i = 0; $i -lt 90; $i++) { Start-Sleep 2; if ($p.HasExited -and (Test-Path $fmExe) -and (Get-Service FastmediaAssistenza -EA SilentlyContinue) -and -not @(Get-CimInstance Win32_Process | Where-Object { "$($_.CommandLine)" -match '--silent-install' }).Count) { break } }
Start-Sleep 10
Write-Host "FastmediaAssistenza $(Stato FastmediaAssistenza), RustDesk $(Stato RustDesk)"
Write-Host "id FM (SYSTEM): $(Sys "& '$fmExe' --get-id")"
Write-Host "id RD (SYSTEM, RustDesk fermo, FM acceso): $(Sys "& '$rdExe' --get-id")"
Write-Host "password FM (SYSTEM): $(Sys "& '$fmExe' --password Prova90PasswordTre")"
Avvio
Cfg FastmediaAssistenza; Cfg RustDesk
Write-Host "--- FM tolto (finto antivirus), configurazione di FM copiata su RustDesk, RustDesk riacceso"
Stop-Service FastmediaAssistenza -Force -EA SilentlyContinue; & taskkill.exe /F /IM FastmediaAssistenza.exe 2>&1 | Out-Null; New-Item -ItemType Directory -Force C:\quarantena | Out-Null; Move-Item $fmExe C:\quarantena\x.exe -Force
foreach ($r in $svcCfg, $sysCfg) { $da = Join-Path $r "FastmediaAssistenza\config"; $a = Join-Path $r "RustDesk\config"; if (Test-Path $da) { New-Item -ItemType Directory -Force $a | Out-Null; Get-ChildItem $da -File | Where-Object { $_.Name -like 'FastmediaAssistenza*' } | ForEach-Object { Copy-Item $_.FullName (Join-Path $a ($_.Name -replace '^FastmediaAssistenza', 'RustDesk')) -Force } } }
Set-Service RustDesk -StartupType Automatic; Start-Service RustDesk; Start-Sleep 8
Write-Host "RustDesk $(Stato RustDesk); id (SYSTEM): $(Sys "& '$rdExe' --get-id")"
Cfg RustDesk
Write-Host "password RD (SYSTEM): $(Sys "& '$rdExe' --password Prova90PasswordQuattro")"
Cfg RustDesk

Write-Host "===== 4. --uninstall di RustDesk fermo e disattivato (da SYSTEM)"
Stop-Service RustDesk -Force; Set-Service RustDesk -StartupType Disabled; Get-Process rustdesk -EA SilentlyContinue | Stop-Process -Force; Start-Sleep 2
Write-Host "uninstall: $(Sys "`$q = Start-Process -FilePath '$rdExe' -ArgumentList '--uninstall' -PassThru; `$null = `$q.WaitForExit(120000); 'codice ' + `$q.ExitCode")"
for ($i = 0; $i -lt 30 -and (Get-Service RustDesk -EA SilentlyContinue); $i++) { Start-Sleep 2 }
Write-Host "dopo: servizio $(Stato RustDesk), programma $(Test-Path $rdExe), voce $(Test-Path 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\RustDesk'), config $(Test-Path "$svcCfg\RustDesk\config")"
Avvio
exit 0
