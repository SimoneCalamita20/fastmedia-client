# Prova su Windows del comando dell'accesso diretto generato dalla console (lavoro 59), con una finta console locale.
# CASO=migrazione: c'e' RustDesk ufficiale -> FastmediaAssistenza con lo stesso ID, RustDesk tolto.
# CASO=nuovo: PC senza niente -> FastmediaAssistenza; poi il comando a interruttore spento non mette RustDesk accanto.
$ErrorActionPreference = "Stop"; $ProgressPreference = "SilentlyContinue"
$errori = @(); . ./prove/collegamenti.ps1
function Esito($nome, $ok, $extra = "") { if ($ok) { Write-Host "PASSA    $nome" } else { Write-Host "FALLISCE $nome  [$extra]"; $script:errori += $nome } }
function Leggi-Id($exe) { for ($i = 0; $i -lt 20; $i++) { $id = ((& $exe --get-id | Out-String).Trim()) -replace '[^0-9]', ''; if ($id) { return $id }; Start-Sleep 2 }; return "" }
function Ricevuti { @(Get-Content ricevuti.jsonl -ErrorAction SilentlyContinue | ForEach-Object { $_ | ConvertFrom-Json } | Where-Object { $_.path -like '*/registra' }) }
$rdExe = Join-Path $env:ProgramFiles "RustDesk\rustdesk.exe"; $fmExe = Join-Path $env:ProgramFiles "FastmediaAssistenza\FastmediaAssistenza.exe"
Remove-Item ricevuti.jsonl -ErrorAction SilentlyContinue
# il comando arriva da una console di prova (programma finto): qui si mette l'impronta vera della release
foreach ($f in @("prove/comando-acceso.ps1", "prove/comando-spento.ps1", "prove/comando-msi-installa.ps1")) {
  $t = [IO.File]::ReadAllText((Resolve-Path $f)) -replace "\`$marchioSha = '[0-9A-F]{64}'", "`$marchioSha = '$($env:SHA_FM.ToUpper())'"
  [IO.File]::WriteAllText((Join-Path (Get-Location) $f), $t)
}
Esito "impronta vera nel comando" ((Get-Content -Raw prove/comando-acceso.ps1) -match [regex]::Escape($env:SHA_FM.ToUpper()))
$console = Start-Process -FilePath python -ArgumentList "prove/console-finta.py" -PassThru -NoNewWindow
Start-Sleep 3
$idVecchio = ""
if ($env:CASO -like "*migrazione") {
  $rd = Join-Path $env:TEMP "rustdesk.exe"
  Invoke-WebRequest "https://github.com/rustdesk/rustdesk/releases/download/1.5.3/rustdesk-1.5.3-x86_64.exe" -OutFile $rd -UseBasicParsing
  $p = Start-Process -FilePath $rd -ArgumentList "--silent-install" -PassThru
  for ($i = 0; $i -lt 90; $i++) { Start-Sleep 2; if ($p.HasExited -and (Test-Path $rdExe) -and (Get-Service RustDesk -ErrorAction SilentlyContinue) -and -not @(Get-CimInstance Win32_Process | Where-Object { "$($_.CommandLine)" -match '--silent-install' }).Count) { break } }
  $idVecchio = Leggi-Id $rdExe
  Esito "RustDesk ufficiale installato (ID $idVecchio)" ($idVecchio.Length -ge 8)
  # profilo di un altro utente: chi installa (amministratore o SYSTEM) non deve scriverci niente
  $altro = "$env:SystemDrive\Users\finto\AppData\Roaming"; New-Item -ItemType Directory -Force "$altro\RustDesk\config" | Out-Null
  Set-Content "$altro\RustDesk\config\RustDesk_prova.toml" "prova = 'x'"
}
if ($env:CASO -like "*nuovo") { Metti-Altrui }
if ($env:CASO -like "msi-*") {
  # come l'MSI: installa.ps1 accanto al programma (qui da amministratore, nell'MSI come SYSTEM)
  $dir = Join-Path $env:TEMP "msi59"; New-Item -ItemType Directory -Force $dir | Out-Null
  Copy-Item prove/comando-msi-installa.ps1 (Join-Path $dir "installa.ps1"); Copy-Item prove/comando-msi-disinstalla.ps1 (Join-Path $dir "disinstalla.ps1")
  Invoke-WebRequest "https://github.com/SimoneCalamita20/fastmedia-client/releases/download/v1.5.3-fm2/FastmediaAssistenza.exe" -OutFile (Join-Path $dir "FastmediaAssistenza.exe") -UseBasicParsing
  Write-Host "===== installa.ps1 dell'MSI ====="
  & powershell.exe -NoProfile -ExecutionPolicy Bypass -File (Join-Path $dir "installa.ps1")
  Esito "installa.ps1: uscita 0" ($LASTEXITCODE -eq 0) $LASTEXITCODE
  Get-Content "$env:windir\Temp\fastmedia-rustdesk.log" -ErrorAction SilentlyContinue | ForEach-Object { Write-Host "  | $_" }
  Write-Host "================================="
} else {
  Write-Host "===== comando (interruttore acceso) ====="
  & ([scriptblock]::Create((Get-Content -Raw prove/comando-acceso.ps1))) *>&1 | ForEach-Object { Write-Host "  | $_" }
  Write-Host "========================================="
}
Esito "FastmediaAssistenza installato e servizio attivo" ((Test-Path $fmExe) -and (Get-Service FastmediaAssistenza -ErrorAction SilentlyContinue).Status -eq "Running")
Esito "RustDesk ufficiale assente (programma e servizio)" (-not (Test-Path $rdExe) -and -not (Get-Service RustDesk -ErrorAction SilentlyContinue))
$id = Leggi-Id $fmExe
$r = @(Ricevuti)
Esito "console: una registrazione con l'ID del PC e una password di 20 caratteri" ($r.Count -eq 1 -and $r[0].id -eq $id -and $r[0].password_lunga -eq 20) ($r | ConvertTo-Json -Compress)
if ($env:CASO -like "*migrazione") {
  Esito "stesso ID di RustDesk" ($id -eq $idVecchio) "$idVecchio -> $id"
  Esito "nei profili degli utenti non e' stato scritto niente" ((Test-Path "$altro\RustDesk\config\RustDesk_prova.toml") -and -not (Test-Path "$altro\FastmediaAssistenza"))
}
Esito "segreto del PC salvato" (Test-Path "$env:windir\System32\config\systemprofile\AppData\Local\Fastmedia\pc-segreto.txt")
Esito "release installata ricordata" ((Get-Content -Raw "$env:ProgramData\Fastmedia\programma-release.txt").Trim() -match '^v\d+\.\d+\.\d+-fm\d+$')
if ($env:CASO -like "*nuovo") { Esito "i «RustDesk» che aprono un altro programma restano" (Altrui-Restano) (Testo-Collegamenti) }
Esito "un solo collegamento «Assistenza Fastmedia» sul desktop e uno nel menu" (Uno-Solo $fmExe) (Testo-Collegamenti)


if ($env:CASO -eq "nuovo") {
  Write-Host "===== comando (interruttore spento) ====="
  & ([scriptblock]::Create((Get-Content -Raw prove/comando-spento.ps1))) *>&1 | ForEach-Object { Write-Host "  | $_" }
  Write-Host "========================================="
  Esito "spento: RustDesk non installato accanto" (-not (Test-Path $rdExe) -and -not (Get-Service RustDesk -ErrorAction SilentlyContinue))
  $r = @(Ricevuti)
  Esito "spento: seconda registrazione con lo stesso ID" ($r.Count -eq 2 -and $r[1].id -eq $id) ($r | ConvertTo-Json -Compress)
}
if ($env:CASO -like "msi-*") {
  Write-Host "===== disinstalla.ps1 dell'MSI ====="
  Metti-Altrui
  & powershell.exe -NoProfile -ExecutionPolicy Bypass -File (Join-Path $dir "disinstalla.ps1")
  Get-Content "$env:windir\Temp\fastmedia-rustdesk.log" -Tail 6 -ErrorAction SilentlyContinue | ForEach-Object { Write-Host "  | $_" }
  for ($i = 0; $i -lt 90 -and (Test-Path $fmExe) -and $env:CASO -eq "msi-nuovo"; $i++) { Start-Sleep 2 }
  Write-Host "dopo: programma $(Test-Path $fmExe), servizio $((Get-Service FastmediaAssistenza -EA SilentlyContinue).Status), cartella: $(@(Get-ChildItem (Split-Path $fmExe) -EA SilentlyContinue | Select-Object -First 8 | ForEach-Object Name) -join ', ')"
  Write-Host "processi: $(@(Get-CimInstance Win32_Process | Where-Object { $_.Name -match 'Fastmedia' } | ForEach-Object { "$($_.ProcessId) $($_.CommandLine)" }) -join ' || ')"
  Get-ChildItem "$env:windir\System32\config\systemprofile\AppData\Roaming\FastmediaAssistenza\log\uninstall*" -Recurse -File -EA SilentlyContinue | ForEach-Object { Write-Host "== $($_.FullName)"; Get-Content $_.FullName -Tail 15 | ForEach-Object { Write-Host "   $_" } }
  Esito "i «RustDesk» che aprono un altro programma restano anche disinstallando" (Altrui-Restano) (Testo-Collegamenti)
  Esito "dopo la disinstallazione: collegamento solo se il programma resta" $(if ($env:CASO -eq "msi-nuovo") { -not (Testo-Collegamenti) } else { Uno-Solo $fmExe }) (Testo-Collegamenti)
  if ($env:CASO -eq "msi-nuovo") { Esito "disinstallazione: FastmediaAssistenza tolto (l'aveva messo l'MSI su un PC vuoto)" (-not (Test-Path $fmExe) -and -not (Get-Service FastmediaAssistenza -ErrorAction SilentlyContinue)) }
  else { Esito "disinstallazione: FastmediaAssistenza resta (ha preso il posto del RustDesk del cliente)" ((Test-Path $fmExe) -and (Get-Service FastmediaAssistenza -ErrorAction SilentlyContinue)) }
}
Stop-Process -Id $console.Id -Force -ErrorAction SilentlyContinue
if ($errori.Count) { Write-Host "ERRORI: $($errori -join '; ')"; exit 1 } else { Write-Host "TUTTO OK" }
