# Prova della migrazione da RustDesk ufficiale a FastmediaAssistenza con lo stesso ID (lavoro 59).
# Gira su un runner Windows di GitHub: niente dati veri, password di prova usa e getta.
$ErrorActionPreference = "Stop"
$ProgressPreference = "SilentlyContinue"
$REL = $env:RELEASE; $SHA_FM = $env:SHA_FM; $SHA_RD = "523ba0efbf62a21739961b62c7daaffb44d3da86139c546b364fd4e1333ed249"
$errori = @()
function Esito($nome, $ok, $extra = "") { if ($ok) { Write-Host "PASSA    $nome" } else { Write-Host "FALLISCE $nome  [$extra]"; $script:errori += $nome } }
function Aspetta-Servizio($n, $sec = 120) { for ($i = 0; $i -lt $sec / 2; $i++) { $s = Get-Service -Name $n -ErrorAction SilentlyContinue; if ($s -and $s.Status -eq "Running") { return $true }; Start-Sleep 2 }; return $false }
function Installa($setup, $exe, $svc) {
  $p = Start-Process -FilePath $setup -ArgumentList "--silent-install" -PassThru
  for ($i = 0; $i -lt 90; $i++) {
    Start-Sleep 2
    if (-not $p.HasExited) { continue }
    $ancora = @(Get-CimInstance Win32_Process -ErrorAction SilentlyContinue | Where-Object { "$($_.CommandLine)" -match '--silent-install' })
    if (-not $ancora.Count -and (Test-Path $exe) -and (Get-Service -Name $svc -ErrorAction SilentlyContinue)) { break }
  }
}
function Leggi-Id($exe) { for ($i = 0; $i -lt 20; $i++) { $id = ((& $exe --get-id | Out-String).Trim()) -replace '[^0-9]', ''; if ($id) { return $id }; Start-Sleep 2 }; return "" }

$work = Join-Path $env:TEMP "prova59"; New-Item -ItemType Directory -Force $work | Out-Null
$rd = Join-Path $work "rustdesk.exe"; $fm = Join-Path $work "FastmediaAssistenza.exe"
Invoke-WebRequest "https://github.com/rustdesk/rustdesk/releases/download/1.5.3/rustdesk-1.5.3-x86_64.exe" -OutFile $rd -UseBasicParsing
Esito "impronta RustDesk ufficiale" ((Get-FileHash $rd -Algorithm SHA256).Hash -eq $SHA_RD)
Invoke-WebRequest "https://github.com/SimoneCalamita20/fastmedia-client/releases/download/$REL/FastmediaAssistenza.exe" -OutFile $fm -UseBasicParsing
Esito "impronta FastmediaAssistenza $REL" ((Get-FileHash $fm -Algorithm SHA256).Hash -eq $SHA_FM)

# 1. RustDesk ufficiale
$exeRD = Join-Path $env:ProgramFiles "RustDesk\rustdesk.exe"
Installa $rd $exeRD "RustDesk"
Esito "RustDesk installato e servizio attivo" ((Test-Path $exeRD) -and (Aspetta-Servizio "RustDesk"))
$idVecchio = Leggi-Id $exeRD
Esito "RustDesk: ID letto" ($idVecchio.Length -ge 9) $idVecchio
Write-Host "ID di RustDesk: $idVecchio"
$out = (& $exeRD --password "Prova-59-usa-e-getta" | Out-String).Trim()
Esito "RustDesk: password salvata (Done!)" ($out -match 'Done!') $out

# 2. migrazione: RustDesk fermo e disattivato, configurazione copiata col nome nuovo
Stop-Service -Name RustDesk -Force -ErrorAction SilentlyContinue
Set-Service -Name RustDesk -StartupType Disabled
Get-Process -Name rustdesk -ErrorAction SilentlyContinue | Stop-Process -Force -ErrorAction SilentlyContinue
Start-Sleep 2
$radici = @("$env:windir\ServiceProfiles\LocalService\AppData\Roaming", "$env:windir\System32\config\systemprofile\AppData\Roaming")
$radici += @(Get-ChildItem "$env:SystemDrive\Users\*\AppData\Roaming" -Directory -ErrorAction SilentlyContinue | ForEach-Object { $_.FullName })
$copiati = 0
foreach ($r in $radici) {
  $da = Join-Path $r "RustDesk\config"; $a = Join-Path $r "FastmediaAssistenza\config"
  if (-not (Test-Path -LiteralPath $da)) { continue }
  Write-Host "configurazione in $da :" (@(Get-ChildItem -LiteralPath $da -Force | ForEach-Object { $_.Name }) -join ', ')
  New-Item -ItemType Directory -Force -Path $a | Out-Null
  Get-ChildItem -LiteralPath $da -File -Force | Where-Object { $_.Name -like 'RustDesk*' } | ForEach-Object {
    Copy-Item -LiteralPath $_.FullName -Destination (Join-Path $a ($_.Name -replace '^RustDesk', 'FastmediaAssistenza')) -Force; $copiati++ }
}
Esito "configurazione copiata" ($copiati -gt 0) $copiati

# 3. FastmediaAssistenza
$exeFM = Join-Path $env:ProgramFiles "FastmediaAssistenza\FastmediaAssistenza.exe"
Installa $fm $exeFM "FastmediaAssistenza"
Esito "FastmediaAssistenza installato e servizio attivo" ((Test-Path $exeFM) -and (Aspetta-Servizio "FastmediaAssistenza"))
Esito "custom_.txt installato" (Test-Path (Join-Path $env:ProgramFiles "FastmediaAssistenza\custom_.txt"))
$idNuovo = Leggi-Id $exeFM
Write-Host "ID di FastmediaAssistenza: $idNuovo"
Esito "stesso ID dopo la migrazione" ($idNuovo -eq $idVecchio) "$idVecchio -> $idNuovo"
$out = (& $exeFM --config "=0nI9MGe4tkbW9EOyBVOV1mVZBjWolTeMJHdMtUWuNVZIBDWpZDZxMDcCNTexljI6ISeltmIsICdp5SYpRWZtR3chZmLrNXZkR3c1J3LvozcwRHdoJiOikGchJCLiQXauEWakVWb0NXYm5yazVGZ0NXdyJiOikXYsVmciwiI0lmLhlGZl1GdzFmZus2clRGdzVnciojI0N3boJye" | Out-String).Trim()
Start-Sleep 3
$out = (& $exeFM --password "Prova-59-usa-e-getta-2" | Out-String).Trim()
Esito "FastmediaAssistenza: password salvata (Done!)" ($out -match 'Done!') $out
Esito "RustDesk ufficiale fermo" (-not (Get-Process -Name rustdesk -ErrorAction SilentlyContinue))

# 4. via il RustDesk ufficiale
$p = Start-Process -FilePath $exeRD -ArgumentList "--uninstall" -PassThru
for ($i = 0; $i -lt 60; $i++) { Start-Sleep 2; if (-not (Get-Service -Name RustDesk -ErrorAction SilentlyContinue) -and -not (Test-Path $exeRD)) { break } }
Esito "RustDesk ufficiale disinstallato (servizio e programma)" (-not (Get-Service -Name RustDesk -ErrorAction SilentlyContinue) -and -not (Test-Path $exeRD))
Esito "FastmediaAssistenza ancora attivo" (Aspetta-Servizio "FastmediaAssistenza" 30)
$idDopo = Leggi-Id $exeFM
Esito "ID uguale anche dopo aver tolto RustDesk" ($idDopo -eq $idVecchio) "$idVecchio -> $idDopo"
Restart-Service -Name FastmediaAssistenza
Esito "riavvio del servizio: ID uguale" ((Leggi-Id $exeFM) -eq $idVecchio)
Write-Host "Collegamenti sul desktop pubblico:" (@(Get-ChildItem "$env:PUBLIC\Desktop" -ErrorAction SilentlyContinue | ForEach-Object { $_.Name }) -join ', ')
if ($errori.Count) { Write-Host "ERRORI: $($errori -join '; ')"; exit 1 } else { Write-Host "TUTTO OK" }
