# Prova su Windows del comando dell'accesso diretto generato dalla console (lavoro 59), con una finta console locale.
# CASO=migrazione: c'e' RustDesk ufficiale -> FastmediaAssistenza con lo stesso ID, RustDesk tolto.
# CASO=system-migrazione: come migrazione, ma lanciato da SYSTEM (come fa Atera). CASO=pwsh-nuovo: come nuovo, in PowerShell 7.
# CASO=zip: installa-fastmedia.ps1 del pacchetto per GPO e Intune, da SYSTEM, con l'MSI ufficiale di RustDesk; poi una seconda volta.
# CASO=msi-sopra: RustDesk messo dal suo MSI ufficiale, poi l'MSI unico col marchio gia' pubblicato (3.0.3), solo programma.
# CASO=msi-rdmsi-migrazione: come msi-migrazione, ma RustDesk era stato messo dal suo MSI: deve restare fermo e disattivato.
# CASO=aggiorna: dalla fm3 (RustDesk 1.5.3) alla fm4 (1.5.5, lavoro 80) sullo stesso PC. CASO=nuovo-id, cartelle, dopo-msi, profili: lavoro 68, spiegati piu' sotto.
# CASO=...id-diverso-migrazione e msi-sopra-id-diverso: RustDesk ha un ID che non e' quello calcolato dalla scheda di rete (capita sui PC veri).
# CASO=lettura-id-diverso: per quanto tempo, dopo il riavvio del servizio, «--get-id» dice un ID che non e' quello vero.
# Delle cartelle si guarda solo di chi sono e con quali permessi: nessun attacco.
# CASO=nuovo: PC senza niente -> FastmediaAssistenza; poi il comando a interruttore spento non mette RustDesk accanto.
$ErrorActionPreference = "Stop"; $ProgressPreference = "SilentlyContinue"
$errori = @(); . ./prove/collegamenti.ps1
function Esito($nome, $ok, $extra = "") { if ($ok) { Write-Host "PASSA    $nome" } else { Write-Host "FALLISCE $nome  [$extra]"; $script:errori += $nome } }
function Leggi-Id($exe) { for ($i = 0; $i -lt 20; $i++) { $id = ((& $exe --get-id | Out-String).Trim()) -replace '[^0-9]', ''; if ($id) { return $id }; Start-Sleep 2 }; return "" }
function Id-Diverso($vecchio) {
  # come «nuovo ID» del comando: si scrive nella configurazione del servizio, a servizio fermo; poi si aspetta che sia stabile
  $n = "$(Get-Random -Minimum 600000000 -Maximum 999999999)"
  Stop-Service RustDesk -Force; Get-Process rustdesk -EA SilentlyContinue | Stop-Process -Force -EA SilentlyContinue; Start-Sleep 2
  $f = "$env:windir\ServiceProfiles\LocalService\AppData\Roaming\RustDesk\config\RustDesk.toml"
  $righe = @(Get-Content $f | Where-Object { $_ -notmatch '^\s*(id|enc_id)\s*=' }); [IO.File]::WriteAllLines($f, [string[]](@("id = '$n'") + $righe))
  Start-Service RustDesk; Start-Sleep 15; $a = Leggi-Id $rdExe; Start-Sleep 10; $b = Leggi-Id $rdExe
  Esito "RustDesk con un ID diverso da quello della scheda di rete ($vecchio -> $b)" ($a -eq $n -and $b -eq $n) "$n, $a, $b"
  return $b
}
function Dopo-Ritorno($vecchio) {
  # il passaggio si e' fermato: RustDesk deve essere tornato com'era, e la console non deve aver ricevuto niente
  Write-Host "----- passaggio non riuscito: com'e' rimasto RustDesk -----"; Start-Sleep 20
  $s = Get-Service RustDesk -EA SilentlyContinue
  Esito "ritorno: RustDesk attivo e automatico" ((Test-Path $rdExe) -and "$($s.Status)/$($s.StartType)" -eq "Running/Automatic") "$($s.Status)/$($s.StartType)"
  Esito "ritorno: RustDesk ha l'ID di prima" ((Leggi-Id $rdExe) -eq $vecchio) "$vecchio -> $(Leggi-Id $rdExe)"
  Esito "ritorno: niente registrato in console" (-not @(Ricevuti).Count)
  Esito "ritorno: il servizio di FastmediaAssistenza non c'e' piu'" (-not (Get-Service FastmediaAssistenza -EA SilentlyContinue))
}
function Ricevuti { @(Get-Content ricevuti.jsonl -ErrorAction SilentlyContinue | ForEach-Object { $_ | ConvertFrom-Json } | Where-Object { $_.path -like '*/registra' }) }
$rdExe = Join-Path $env:ProgramFiles "RustDesk\rustdesk.exe"; $fmExe = Join-Path $env:ProgramFiles "FastmediaAssistenza\FastmediaAssistenza.exe"
Remove-Item ricevuti.jsonl -ErrorAction SilentlyContinue
$stato = "$env:ProgramData\Fastmedia"; $dll = Join-Path (Split-Path $fmExe) "librustdesk.dll"
# impronte di librustdesk.dll nelle release (dai loro FastmediaAssistenza.msi): fm3 su RustDesk 1.5.3, fm4 su 1.5.5 (lavoro 80)
$DLL_FM3 = "9bb6292f68970923c49b56d9c59d6fc078b13c0c76d42bca0c09f55ea3a22c9f"; $DLL_FM4 = "68f77a8355fe12abd54264f69a997408b52a20d6b30d5738f91353869794b583"
function Impronta($f) { if (Test-Path $f) { (Get-FileHash $f -Algorithm SHA256).Hash.ToLower() } else { "" } }
function Normali($d) { @((Get-Acl -LiteralPath $d).Access | Where-Object { $_.AccessControlType -eq 'Allow' -and $_.IdentityReference -notmatch 'SYSTEM|Administrators|CREATOR OWNER|TrustedInstaller' } | ForEach-Object { "$($_.IdentityReference)" }) }
function Chiusa($d) { $a = Get-Acl -LiteralPath $d; $a.AreAccessRulesProtected -and $a.Owner -match 'SYSTEM|Administrators' -and -not (Normali $d).Count }
function Comando($file, $come = "qui") {
  Write-Host "===== $file ($come) ====="
  if ($come -eq "qui") { & ([scriptblock]::Create((Get-Content -Raw $file))) *>&1 | ForEach-Object { Write-Host "  | $_" } }
  else {
    Set-Content lancia.ps1 "Set-Location '$PWD'; & ([scriptblock]::Create((Get-Content -Raw '$file'))) *>&1 | ForEach-Object { `"`$_`" } | Set-Content uscita.txt; Add-Content uscita.txt `"TEMP dopo: `$env:TEMP`""
    Remove-Item uscita.txt -EA SilentlyContinue
    if ($come -eq "pwsh") { & pwsh -NoProfile -ExecutionPolicy Bypass -File lancia.ps1 }
    else {
      $x = New-ScheduledTaskAction -Execute powershell.exe -Argument "-NoProfile -NonInteractive -ExecutionPolicy Bypass -File `"$PWD\lancia.ps1`""
      Register-ScheduledTask -TaskName prova68 -Action $x -User SYSTEM -RunLevel Highest -Force | Out-Null; Start-ScheduledTask prova68
      for ($i = 0; $i -lt 200; $i++) { Start-Sleep 3; if ((Get-ScheduledTask prova68).State -eq "Ready") { break } }
    }
    Get-Content uscita.txt -EA SilentlyContinue | ForEach-Object { Write-Host "  | $_" }
  }
}
# mentre gira il comando: da che cartella parte il programma scaricato, di chi e', chi ci puo' scrivere; e gli script che RustDesk lancia
$osserva = Start-Job -ArgumentList "$PWD\osserva.txt" { param($f); $visti = @{}
  # gli script dell'installazione durano un attimo: si segna ogni .bat e .vbs appena compare, invece di cercarli fra i processi
  $g = foreach ($d in "$env:windir\Temp", $env:ProgramData) {
    $w = New-Object IO.FileSystemWatcher($d, "*.*"); $w.IncludeSubdirectories = $true; $w.InternalBufferSize = 65536
    Register-ObjectEvent $w Created -MessageData $f -Action { if ($EventArgs.FullPath -match '\.(bat|vbs|cmd)$') {
      $d = Split-Path $EventArgs.FullPath; $a = Get-Acl -LiteralPath $d
      $n = @($a.Access | Where-Object { $_.AccessControlType -eq 'Allow' -and $_.IdentityReference -notmatch 'SYSTEM|Administrators|OWNER RIGHTS' } | ForEach-Object { "$($_.IdentityReference)" })
      Add-Content $Event.MessageData "SCRIPT|$($EventArgs.FullPath)|$($a.Owner)|$(if ($a.AreAccessRulesProtected) { 'chiusa' })|$($n -join ',')" } } | Out-Null
    $w.EnableRaisingEvents = $true; $w }
  Add-Content $f "PRONTO"
  while ($true) {
    Get-CimInstance Win32_Process -EA SilentlyContinue | ForEach-Object {
      $c = "$($_.CommandLine)"; $e = "$($_.ExecutablePath)"
      if ($c -match '--silent-install' -and $e -match 'setup' -and -not $visti[$e]) {
        $visti[$e] = 1; $d = Split-Path $e; $a = Get-Acl -LiteralPath $d
        $n = @($a.Access | Where-Object { $_.AccessControlType -eq 'Allow' -and $_.IdentityReference -notmatch 'SYSTEM|Administrators|CREATOR OWNER|TrustedInstaller' } | ForEach-Object { "$($_.IdentityReference)" })
        Add-Content $f "PROGRAMMA|$d|$($a.Owner)|$($n -join ',')"
      }
    }
    Start-Sleep -Milliseconds 150
  } }
for ($i = 0; $i -lt 60 -and -not (Test-Path osserva.txt); $i++) { Start-Sleep 1 }
Esito "osservatore pronto" (Test-Path osserva.txt)
function Osservati($tipo) { @(Get-Content osserva.txt -EA SilentlyContinue | Where-Object { $_ -like "$tipo|*" }) }
function Controlla-Cartelle($system) {
  Osservati "PROGRAMMA" | ForEach-Object { Write-Host "  visto: $_" }; Osservati "SCRIPT" | ForEach-Object { Write-Host "  visto: $_" }
  $pr = @(Osservati "PROGRAMMA")
  Esito "il programma scaricato parte da una cartella di SYSTEM o Administrators, chiusa agli altri" ($pr.Count -ge 1 -and -not @($pr | Where-Object { $_ -notmatch '\|[^|]*(SYSTEM|Administrators)\|$' }).Count) ($pr -join ' ; ')
  # RustDesk 1.5.3 si fa da solo una cartella a caso in C:\Windows\Temp, chiusa: qui si guarda che lo sia davvero
  $sc = @(Osservati "SCRIPT" | Where-Object { $_ -match 'rustdesk-install' })
  Esito "gli script di installazione partono da cartelle chiuse agli altri utenti" ($sc.Count -ge 1 -and -not @($sc | Where-Object { $_ -notmatch '\|[^|]+\|chiusa\|$' }).Count) ($sc -join ' ; ')
  if ($system) {
    Esito "cartella temporanea di SYSTEM: chiusa agli altri utenti" ((Test-Path "$stato\temp") -and (Chiusa "$stato\temp")) }
  Esito "ProgramData\Fastmedia: chiusa agli altri utenti" ((Test-Path $stato) -and (Chiusa $stato)) ((Normali $stato) -join ', ')
  Esito "nessuna cartella di lavoro rimasta" (-not @(Get-ChildItem $stato -Directory -Filter 'lavoro-*' -EA SilentlyContinue).Count)
  $ico = "$stato\fastmedia.ico"
  Esito "l'icona dei collegamenti la leggono tutti, ma non la cambiano" ((Test-Path $ico) -and @((Get-Acl $ico).Access | Where-Object { $_.IdentityReference -match 'Users' -and $_.FileSystemRights -match 'Read' -and $_.FileSystemRights -notmatch 'Write|Modify|Full' }).Count -eq 1)
}
# il comando arriva da una console di prova (programma finto): qui si mette l'impronta vera della release
foreach ($f in @("prove/comando-acceso.ps1", "prove/comando-spento.ps1", "prove/comando-nuovo-id.ps1", "prove/comando-zip.ps1", "prove/comando-msi-installa.ps1")) {
  $t = [IO.File]::ReadAllText((Resolve-Path $f)) -replace "\`$marchioSha = '[0-9A-F]{64}'", "`$marchioSha = '$($env:SHA_FM.ToUpper())'"
  [IO.File]::WriteAllText((Join-Path (Get-Location) $f), $t)
}
Esito "impronta vera nel comando" ((Get-Content -Raw prove/comando-acceso.ps1) -match [regex]::Escape($env:SHA_FM.ToUpper()))
$console = Start-Process -FilePath python -ArgumentList "prove/console-finta.py" -PassThru -NoNewWindow
Start-Sleep 3
$idVecchio = ""
if ($env:CASO -like "*migrazione" -or $env:CASO -eq "profili") {
  $rd = Join-Path $env:TEMP "rustdesk.exe"
  Invoke-WebRequest "https://github.com/rustdesk/rustdesk/releases/download/1.5.3/rustdesk-1.5.3-x86_64.exe" -OutFile $rd -UseBasicParsing
  if ($env:CASO -like "*rdmsi*") {
    Invoke-WebRequest "https://github.com/rustdesk/rustdesk/releases/download/1.5.3/rustdesk-1.5.3-x86_64.msi" -OutFile "$env:TEMP\rd.msi" -UseBasicParsing
    $p = Start-Process msiexec.exe -ArgumentList "/i `"$env:TEMP\rd.msi`" /qn /norestart" -PassThru -Wait
  } else { $p = Start-Process -FilePath $rd -ArgumentList "--silent-install" -PassThru }
  for ($i = 0; $i -lt 90; $i++) { Start-Sleep 2; if ($p.HasExited -and (Test-Path $rdExe) -and (Get-Service RustDesk -ErrorAction SilentlyContinue) -and -not @(Get-CimInstance Win32_Process | Where-Object { "$($_.CommandLine)" -match '--silent-install' }).Count) { break } }
  $idVecchio = Leggi-Id $rdExe
  Esito "RustDesk ufficiale installato (ID $idVecchio)" ($idVecchio.Length -ge 8)
  if ($env:CASO -like "*id-diverso*") { $idVecchio = Id-Diverso $idVecchio | Select-Object -Last 1 }
  # profilo di un altro utente: chi installa (amministratore o SYSTEM) non deve scriverci niente
  $altro = "$env:SystemDrive\Users\finto\AppData\Roaming"; New-Item -ItemType Directory -Force "$altro\RustDesk\config" | Out-Null
  Set-Content "$altro\RustDesk\config\RustDesk_prova.toml" "prova = 'x'"
}
if ($env:CASO -like "*nuovo") { Metti-Altrui }
if ($env:CASO -eq "aggiorna") {
  # prima la fm3 (RustDesk 1.5.3), installata col comando come l'avrebbe messa la console di ieri
  $t = (Get-Content -Raw prove/comando-acceso.ps1) -replace "\`$marchioRel = 'v[^']*'; \`$marchioSha = '[0-9A-F]{64}'", "`$marchioRel = 'v1.5.3-fm3'; `$marchioSha = 'D7F6EF02D95A89EEA73019DBA554EEC74CE1785E24485D139AE029812184D771'"
  [IO.File]::WriteAllText("$PWD\fm3.ps1", $t); Comando "fm3.ps1"
  Esito "prima c'e' la fm3" ((Impronta $dll) -eq $DLL_FM3 -and (Get-Content -Raw "$stato\programma-release.txt").Trim() -eq "v1.5.3-fm3") (Impronta $dll)
  $idVecchio = Leggi-Id $fmExe; Esito "fm3: registrata" (@(Ricevuti).Count -eq 1 -and $idVecchio.Length -ge 8) $idVecchio
  Remove-Item ricevuti.jsonl -EA SilentlyContinue
}
if ($env:CASO -eq "cartelle") {
  # ProgramData\Fastmedia e la cartella fissa di prima ci sono gia' e non sono di un amministratore: la prima si mette da parte, la seconda non si usa
  $fissa = "$env:windir\Temp\fastmedia-assistenza"
  foreach ($d in $stato, $fissa) { New-Item -ItemType Directory -Force $d | Out-Null; Set-Content "$d\piantato.txt" x }
  Set-Content "$stato\programma-release.txt" "v1.5.5-fm4"   # la release giusta: se si credesse al file piantato non si installerebbe niente
  foreach ($d in $stato, $fissa) { icacls $d /setowner "*S-1-5-32-545" /T | Out-Null }
  Esito "cartelle di prova di un altro proprietario" ((Get-Acl $stato).Owner -match 'Users' -and (Get-Acl $fissa).Owner -match 'Users')
}
if ($env:CASO -eq "dopo-msi") {
  # sul PC e' gia' passato l'MSI unico pubblicato (msi-v3.0.3), che ha chiuso la cartella; GENERICO=1: solo programma, niente console
  $m = "$env:TEMP\Fastmedia-Assistenza.msi"
  Invoke-WebRequest "https://github.com/SimoneCalamita20/fastmedia-client/releases/download/msi-v3.0.3/Fastmedia-Assistenza.msi" -OutFile $m -UseBasicParsing
  Esito "MSI unico pubblicato: impronta giusta" ((Impronta $m) -eq "eabd7c5cb367659b3ffc06c6b441c8f2bd4c9c2a3bce2459a0827d9381165bcd")
  $p = Start-Process msiexec.exe -ArgumentList "/i `"$m`" GENERICO=1 /qn" -PassThru -Wait
  $idVecchio = Leggi-Id $rdExe; Esito "MSI unico installato, con RustDesk" ($p.ExitCode -eq 0 -and $idVecchio.Length -ge 8) $p.ExitCode
}
if ($env:CASO -eq "lettura-id-diverso") {
  Invoke-WebRequest "https://github.com/rustdesk/rustdesk/releases/download/1.5.3/rustdesk-1.5.3-x86_64.msi" -OutFile "$env:TEMP\rd.msi" -UseBasicParsing
  Start-Process msiexec.exe -ArgumentList "/i `"$env:TEMP\rd.msi`" /qn /norestart" -Wait; $mac = Leggi-Id $rdExe; $idVecchio = Id-Diverso $mac | Select-Object -Last 1
  $corpo = @'
$rd = "$env:ProgramFiles\RustDesk\rustdesk.exe"
foreach ($ms in 0, 0, 0, 250, 500, 1000, 1500, 2000, 2000, 2000, 3000, 5000) {
  Restart-Service RustDesk; Start-Sleep -Milliseconds $ms; $t = Get-Date
  $a = ((& $rd --get-id | Out-String).Trim()) -replace '[^0-9]', ''; $d = [int]((Get-Date) - $t).TotalMilliseconds
  Start-Sleep 6; $b = ((& $rd --get-id | Out-String).Trim()) -replace '[^0-9]', ''
  Add-Content letture.txt "attesa $ms ms, lettura di $d ms: $a; 6 secondi dopo: $b"
}
Add-Content letture.txt "cartella dei dati di chi lancia: $([Environment]::GetFolderPath('ApplicationData'))"
'@
  foreach ($chi in "SYSTEM", "amministratore") {
    Remove-Item letture.txt -EA SilentlyContinue; Set-Content letture.ps1 "Set-Location '$PWD'`r`n$corpo"
    if ($chi -eq "SYSTEM") {
      $x = New-ScheduledTaskAction -Execute powershell.exe -Argument "-NoProfile -ExecutionPolicy Bypass -File `"$PWD\letture.ps1`""
      Register-ScheduledTask -TaskName letture -Action $x -User SYSTEM -RunLevel Highest -Force | Out-Null; Start-ScheduledTask letture
      for ($i = 0; $i -lt 100; $i++) { Start-Sleep 3; if ((Get-ScheduledTask letture).State -eq "Ready") { break } }
    } else { & powershell.exe -NoProfile -ExecutionPolicy Bypass -File letture.ps1 }
    Get-Content letture.txt | ForEach-Object { Write-Host "  LETTURA $chi (vero $idVecchio, scheda di rete $mac): $_" }
  }
  Esito "passato qualche secondo l'ID e' sempre quello vero" ((Leggi-Id $rdExe) -eq $idVecchio)
  Stop-Job $osserva; Stop-Process -Id $console.Id -Force -EA SilentlyContinue
  if ($errori.Count) { Write-Host "ERRORI: $($errori -join '; ')"; exit 1 } else { Write-Host "TUTTO OK"; exit 0 }
}
if ($env:CASO -like "msi-sopra*") {
  $m1 = "$env:TEMP\rustdesk-1.5.3-x86_64.msi"; # nome con una sede inventata, senza codice dell'accesso diretto: il pacchetto non parla con la console
  $testo = python -c "import sys; sys.path.insert(0, 'prove'); import importlib; m = importlib.import_module('nomi-msi'); h = 'sede-a.prova.invalid'; print(m.testo(h, m.chiave('a'), 'https://' + h, '', True))"
  $m2 = "$env:TEMP\Fastmedia-Assistenza-sede-licensed-$testo.msi"
  Invoke-WebRequest "https://github.com/rustdesk/rustdesk/releases/download/1.5.3/rustdesk-1.5.3-x86_64.msi" -OutFile $m1 -UseBasicParsing
  Invoke-WebRequest "https://github.com/SimoneCalamita20/fastmedia-client/releases/download/msi-v3.0.3/Fastmedia-Assistenza-marchio.msi" -OutFile $m2 -UseBasicParsing
  Esito "MSI col marchio pubblicato: impronta giusta" ((Impronta $m2) -eq "458b2e802f773e16025a22be488ffd23025c337f9382fd217b76b84da05e4cc2")
  Start-Process msiexec.exe -ArgumentList "/i `"$m1`" /qn /norestart" -Wait; $idVecchio = Leggi-Id $rdExe
  Esito "RustDesk messo dal suo MSI" ($idVecchio.Length -ge 8) $idVecchio
  if ($env:CASO -like "*id-diverso*") { $idVecchio = Id-Diverso $idVecchio | Select-Object -Last 1 }
  $t0 = Get-Date; $p = Start-Process msiexec.exe -ArgumentList "/i `"$m2`" /qn" -PassThru -Wait
  Get-Content "$env:windir\Temp\fastmedia-rustdesk.log" | ForEach-Object { Write-Host "  | $_" }
  $sv = Get-Service RustDesk -EA SilentlyContinue
  Write-Host "STATO uscita $($p.ExitCode), $([int]((Get-Date) - $t0).TotalSeconds) secondi; RustDesk sul PC: $(Test-Path $rdExe), servizio $($sv.Status)/$($sv.StartType); FastmediaAssistenza: $(Test-Path $fmExe), servizio $((Get-Service FastmediaAssistenza -EA SilentlyContinue).Status)"
  if ($env:CASO -like "*id-diverso*" -and $p.ExitCode) {
    Dopo-Ritorno $idVecchio
    # difetto noto della 3.0.3: il primo lancio legge l'ID troppo presto e si ferma; rilanciato, deve riuscire
    foreach ($volta in 2, 3) { $p = Start-Process msiexec.exe -ArgumentList "/i `"$m2`" /qn" -PassThru -Wait; Write-Host "STATO lancio ${volta}: uscita $($p.ExitCode)" }
    Get-Content "$env:windir\Temp\fastmedia-rustdesk.log" -Tail 8 | ForEach-Object { Write-Host "  | $_" }
    $sv = Get-Service RustDesk -EA SilentlyContinue
  }
  Esito "si lavora con un programma solo, con lo stesso ID" ($p.ExitCode -eq 0 -and (Get-Service FastmediaAssistenza -EA SilentlyContinue).Status -eq "Running" -and "$($sv.Status)" -ne "Running" -and (Leggi-Id $fmExe) -eq $idVecchio)
  Stop-Job $osserva; Stop-Process -Id $console.Id -Force -EA SilentlyContinue
  if ($errori.Count) { Write-Host "ERRORI: $($errori -join '; ')"; exit 1 } else { Write-Host "TUTTO OK"; exit 0 }
}
if ($env:CASO -eq "profili") {
  # manca la configurazione del servizio: il server si legge dal profilo dell'utente, ma solo se il file e' davvero di quell'utente
  Stop-Service RustDesk -Force; Set-Service RustDesk -StartupType Disabled; Get-Process rustdesk -EA SilentlyContinue | Stop-Process -Force -EA SilentlyContinue; Start-Sleep 2
  Remove-Item "$env:windir\ServiceProfiles\LocalService\AppData\Roaming\RustDesk\config\RustDesk2.toml" -Force
  $t = Get-Content -Raw prove/comando-acceso.ps1; $i = $t.IndexOf("function Fm-LeggiProfili"); $j = $t.IndexOf("`n}", $i) + 2
  . ([scriptblock]::Create($t.Substring($i, $j - $i)))
  $pw = ConvertTo-SecureString ("Pv1!" + [guid]::NewGuid().ToString("N").Substring(0, 16)) -AsPlainText -Force
  New-LocalUser normale -Password $pw | Out-Null; Add-LocalGroupMember -SID S-1-5-32-545 -Member normale -EA SilentlyContinue
  $sid = (Get-LocalUser normale).SID.Value
  Start-Process cmd.exe -ArgumentList "/c exit" -Credential (New-Object Management.Automation.PSCredential("$env:COMPUTERNAME\normale", $pw)) -WorkingDirectory C:\ -LoadUserProfile -Wait
  $pr = (Get-ItemProperty "HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\ProfileList\$sid").ProfileImagePath
  $f = "$pr\AppData\Roaming\RustDesk\config\RustDesk2.toml"; New-Item -ItemType Directory -Force (Split-Path $f) | Out-Null
  Remove-Item "$env:APPDATA\RustDesk\config\RustDesk2.toml" -Force -EA SilentlyContinue
  [IO.File]::WriteAllText($f, "rendezvous_server = ''`n[options]`nkey = 'CHIAVEDIALTRI='`ncustom-rendezvous-server = 'altro.prova.invalid'`n")
  icacls $f /setowner "*S-1-5-32-544" | Out-Null
  # lavoro 72: un file di cui non si e' sicuri (qui di «Administrators», ma l'utente non e' amministratore) non si salta piu': esce col
  # segno del dubbio e, se indica un altro server, il comando si ferma senza spostare il PC e senza mandare la chiave alla console
  $u = @(Fm-LeggiProfili RustDesk)
  Esito "file di un altro proprietario nel profilo: esce col segno del dubbio" ($u.Count -eq 1 -and "$($u[0])".StartsWith('#FM-DUBBIO') -and "$($u[0])" -match 'CHIAVEDIALTRI=') ($u -join ' | ')
  $o = Comando "prove/comando-acceso.ps1" 6>&1 | Out-String; Write-Host $o
  $tutte = @(Get-Content ricevuti.jsonl -ErrorAction SilentlyContinue)
  # lavoro 84: arriva solo la riga «installazione non riuscita» (motivo, niente chiave)
  $esiti = @($tutte | Where-Object { $_ -like '*/api/pc/esito*' }); $altre = @($tutte | Where-Object { $_ -notlike '*/api/pc/esito*' })
  Esito "file dubbio con un altro server: il comando si ferma (nel dubbio non sposto il PC), non installa e alla console manda solo il motivo" (-not (Test-Path $fmExe) -and (Test-Path $rdExe) -and -not $altre.Count -and $esiti.Count -eq 1 -and $esiti[0] -match 'nel dubbio' -and $esiti[0] -notmatch 'CHIAVEDIALTRI' -and $o -match 'nel dubbio non sposto il PC') ($tutte -join ' | ')
  Remove-Item ricevuti.jsonl -Force -EA SilentlyContinue
  icacls $f /setowner "*$sid" | Out-Null
  $u = @(Fm-LeggiProfili RustDesk)
  Esito "file dell'utente del profilo: si legge come prima, senza segno del dubbio" ($u.Count -eq 1 -and "$($u[0])" -match 'CHIAVEDIALTRI=' -and -not "$($u[0])".StartsWith('#FM-DUBBIO')) ($u -join ' | ')
  Comando "prove/comando-acceso.ps1"
  Esito "PC gia' su un altro server: non si sposta, non si installa e non si registra niente (Decisione 55)" (-not (Test-Path $fmExe) -and (Test-Path $rdExe) -and -not @(Ricevuti).Count)
  $es = @(Get-Content ricevuti.jsonl -EA SilentlyContinue | Where-Object { $_ -like '*/api/pc/esito*' } | ForEach-Object { $_ | ConvertFrom-Json })
  Esito "lavoro 84: la console riceve l'installazione non riuscita col motivo (niente password)" ($es.Count -eq 1 -and $es[0].motivo -match 'altro server' -and $es[0].da -eq 'comando' -and $es[0].password_lunga -eq 0) ($es | ConvertTo-Json -Compress)
  Stop-Job $osserva; Stop-Process -Id $console.Id -Force -EA SilentlyContinue
  if ($errori.Count) { Write-Host "ERRORI: $($errori -join '; ')"; exit 1 } else { Write-Host "TUTTO OK"; exit 0 }
}
if ($env:CASO -like "msi-*") {
  # come l'MSI: installa.ps1 accanto al programma (qui da amministratore, nell'MSI come SYSTEM)
  $dir = Join-Path $env:TEMP "msi59"; New-Item -ItemType Directory -Force $dir | Out-Null
  Copy-Item prove/comando-msi-installa.ps1 (Join-Path $dir "installa.ps1"); Copy-Item prove/comando-msi-disinstalla.ps1 (Join-Path $dir "disinstalla.ps1")
  Invoke-WebRequest "https://github.com/SimoneCalamita20/fastmedia-client/releases/download/v1.5.5-fm4/FastmediaAssistenza.exe" -OutFile (Join-Path $dir "FastmediaAssistenza.exe") -UseBasicParsing
  # lavoro 81: la cartella dell'MSI di prima («Fastmedia Assistenza») si toglie solo se vuota; con un file dentro resta
  $fmV = "$env:ProgramFiles\Fastmedia Assistenza"; if ($env:CASO -in "msi-nuovo", "msi-migrazione") { New-Item -ItemType Directory -Force $fmV | Out-Null }
  if ($env:CASO -eq "msi-nuovo") { Set-Content "$fmV\altro.txt" "di qualcun altro" }
  Write-Host "===== installa.ps1 dell'MSI ====="
  & powershell.exe -NoProfile -ExecutionPolicy Bypass -File (Join-Path $dir "installa.ps1")
  Esito "installa.ps1: uscita 0" ($LASTEXITCODE -eq 0) $LASTEXITCODE
  if ($env:CASO -eq "msi-nuovo") { Esito "lavoro 81: cartella «Fastmedia Assistenza» con un file dentro: lasciata" (Test-Path "$fmV\altro.txt"); Remove-Item $fmV -Recurse -Force }
  if ($env:CASO -eq "msi-migrazione") { Esito "lavoro 81: cartella «Fastmedia Assistenza» vuota: tolta" (-not (Test-Path $fmV)) }
  Get-Content "$env:windir\Temp\fastmedia-rustdesk.log" -ErrorAction SilentlyContinue | ForEach-Object { Write-Host "  | $_" }
  Write-Host "================================="
} else {
  if ($env:CASO -eq "zip") {
    $z = "$PWD\pacchetto"; New-Item -ItemType Directory -Force $z | Out-Null; Copy-Item prove/comando-zip.ps1 "$z\installa-fastmedia.ps1"
    Invoke-WebRequest "https://github.com/rustdesk/rustdesk/releases/download/1.5.5/rustdesk-1.5.5-x86_64.msi" -OutFile "$z\rustdesk-1.5.5-x86_64.msi" -UseBasicParsing
    $x = New-ScheduledTaskAction -Execute powershell.exe -Argument "-NoProfile -ExecutionPolicy Bypass -File `"$z\installa-fastmedia.ps1`""
    Register-ScheduledTask -TaskName zip68 -Action $x -User SYSTEM -RunLevel Highest -Force | Out-Null
    foreach ($volta in "prima volta", "seconda volta") {
      Start-ScheduledTask zip68; for ($i = 0; $i -lt 200; $i++) { Start-Sleep 3; if ((Get-ScheduledTask zip68).State -eq "Ready") { break } }
      Esito "pacchetto per GPO e Intune, da SYSTEM, ${volta}: uscita 0" ((Get-ScheduledTaskInfo zip68).LastTaskResult -eq 0) (Get-ScheduledTaskInfo zip68).LastTaskResult
    }
    $reg = Get-Content "$env:windir\Temp\fastmedia-rustdesk.log"; $reg | ForEach-Object { Write-Host "  | $_" }
    Esito "registro: scritto l'ID del PC" (($reg -join ' ') -match 'ID di questo computer: \d{8,}')
  } else { Comando "prove/comando-acceso.ps1" $(if ($env:CASO -like "system-*" -or $env:CASO -in "cartelle", "dopo-msi", "nuovo-id", "zip") { "system" } elseif ($env:CASO -like "pwsh-*") { "pwsh" } else { "qui" }) }
}
if ($env:CASO -like "*migrazione" -and -not @(Ricevuti).Count) {
  Dopo-Ritorno $idVecchio
  Stop-Job $osserva; Stop-Process -Id $console.Id -Force -EA SilentlyContinue
  Write-Host "ERRORI: il passaggio si e' fermato; $($errori -join '; ')"; exit 1
}
Esito "FastmediaAssistenza installato e servizio attivo" ((Test-Path $fmExe) -and (Get-Service FastmediaAssistenza -ErrorAction SilentlyContinue).Status -eq "Running")
if ($env:CASO -like "*rdmsi*") { $sv = Get-Service RustDesk -EA SilentlyContinue; Esito "RustDesk messo dal suo MSI: resta, ma fermo e disattivato" ("$($sv.Status)/$($sv.StartType)" -eq "Stopped/Disabled") "$($sv.Status)/$($sv.StartType)" }
else { Esito "RustDesk ufficiale assente (programma e servizio)" (-not (Test-Path $rdExe) -and -not (Get-Service RustDesk -ErrorAction SilentlyContinue)) }
$id = Leggi-Id $fmExe
$r = @(Ricevuti)
Esito "console: una registrazione con l'ID del PC e una password di 20 caratteri" ($r.Count -eq 1 -and $r[0].id -eq $id -and $r[0].password_lunga -eq 20) ($r | ConvertTo-Json -Compress)
if (-not (Test-Path $fmExe)) {
  Get-ChildItem "$env:windir\ServiceProfiles\LocalService\AppData\Roaming\*\config\*.toml" -EA SilentlyContinue | ForEach-Object { Write-Host "  file: $($_.FullName -replace '^.*Roaming', '') $($_.LastWriteTime.ToString('HH:mm:ss.fff')) $($_.Length)" }
  Get-ChildItem "$env:windir\ServiceProfiles\LocalService\AppData\Roaming\RustDesk\log" -Recurse -Filter *.log -EA SilentlyContinue | Select-String 'id updated|UUID_MISMATCH|Generated id|ID is invalid' | ForEach-Object { Write-Host "  registro RustDesk: $($_.Line)" }
  Write-Host "  ID di RustDesk adesso: $(Leggi-Id $rdExe)"
}
Esito "il programma installato e' la fm4 (RustDesk 1.5.5)" ((Impronta $dll) -eq $DLL_FM4) (Impronta $dll)
if ($env:CASO -in "aggiorna", "dopo-msi") { Esito "stesso ID di prima" ($id -eq $idVecchio) "$idVecchio -> $id" }
if ($env:CASO -notlike "msi-*") { Controlla-Cartelle ($env:CASO -like "system-*" -or $env:CASO -in "cartelle", "dopo-msi", "nuovo-id", "zip") }
else { Esito "ProgramData\Fastmedia: chiusa agli altri utenti" (Chiusa $stato) ((Normali $stato) -join ', ') }
if ($env:CASO -eq "cartelle") {
  Esito "cartella di un altro: messa da parte, quello che c'era dentro non conta" (@(Get-ChildItem "$stato.non-fidata-*").Count -eq 1 -and -not (Test-Path "$stato\piantato.txt"))
  Esito "la cartella fissa di prima non si usa" (@(Get-ChildItem $fissa -Force).Count -eq 1)
}
if ($env:CASO -eq "nuovo-id") {
  # PC clonato: ID nuovo dato dal servizio; nelle cartelle degli utenti non si scrive
  $finto = "$env:SystemDrive\Users\finto\AppData\Roaming\FastmediaAssistenza\config\FastmediaAssistenza.toml"
  $mio = "$env:APPDATA\FastmediaAssistenza\config\FastmediaAssistenza.toml"
  foreach ($f in $finto, $mio) { New-Item -ItemType Directory -Force (Split-Path $f) | Out-Null; [IO.File]::WriteAllText($f, "id = '$id'`n") }
  $h = Impronta $finto
  Comando "prove/comando-nuovo-id.ps1" "system"
  $id2 = Leggi-Id $fmExe; $r = @(Ricevuti)
  Esito "ID cambiato" ($id2 -and $id2 -ne $id) "$id -> $id2"
  Esito "console: registrato l'ID nuovo, con quello di prima" ($r.Count -eq 2 -and $r[1].id -eq $id2 -and $r[1].old_id -eq $id) ($r | ConvertTo-Json -Compress)
  Esito "nei profili degli utenti non e' stato scritto niente" ((Impronta $finto) -eq $h -and @(Get-ChildItem (Split-Path $finto) -Force).Count -eq 1) (@(Get-ChildItem (Split-Path $finto) -Force | ForEach-Object Name) -join ', ')
  # un utente che aveva l'ID vecchio apre il programma: lo prende dal servizio, non lo rimette
  $p = Start-Process $fmExe -PassThru; Start-Sleep 25; Get-Process FastmediaAssistenza -EA SilentlyContinue | Where-Object { $_.SessionId -ne 0 -or $_.Id -eq $p.Id } | Stop-Process -Force -EA SilentlyContinue
  Restart-Service FastmediaAssistenza; Start-Sleep 5
  Esito "aperto il programma da un utente con l'ID vecchio e riavviato il servizio: resta l'ID nuovo" ((Leggi-Id $fmExe) -eq $id2) (Leggi-Id $fmExe)
}
if ($env:CASO -like "*migrazione") {
  Esito "stesso ID di RustDesk" ($id -eq $idVecchio) "$idVecchio -> $id"
  Esito "nei profili degli utenti non e' stato scritto niente" ((Test-Path "$altro\RustDesk\config\RustDesk_prova.toml") -and -not (Test-Path "$altro\FastmediaAssistenza"))
}
Esito "segreto del PC salvato" (Test-Path "$env:windir\System32\config\systemprofile\AppData\Local\Fastmedia\pc-segreto.txt")
Esito "release installata ricordata" ((Get-Content -Raw "$env:ProgramData\Fastmedia\programma-release.txt").Trim() -match '^v\d+\.\d+\.\d+-fm\d+$')
if ($env:CASO -like "*nuovo") { Esito "i «RustDesk» che aprono un altro programma restano" (Altrui-Restano) (Testo-Collegamenti) }
Esito "un solo collegamento «Assistenza Fastmedia» sul desktop e uno nel menu" (Uno-Solo $fmExe) (Testo-Collegamenti)


if ($env:CASO -like "*nuovo" -and $env:CASO -notlike "msi-*") {
  # PC dove i file nuovi risultano dell'utente amministratore e non di «Administrators»: al giro dopo i nostri segni devono esserci ancora
  $t = Get-Content -Raw prove/comando-acceso.ps1; $i = $t.IndexOf('$fmSystem = ['); $j = $t.IndexOf('# Modifica rapida')
  . ([scriptblock]::Create($t.Substring($i, $j - $i))); $segno = "$stato\programma-release.txt"; $io = "*" + [Security.Principal.WindowsIdentity]::GetCurrent().User.Value
  icacls $segno /setowner $io | Out-Null; $primaSegno = (Get-Acl $segno).Owner
  Fm-Fine; Fm-Blinda $fmStato
  Esito "segni scritti da un amministratore col suo nome: tenuti" ($primaSegno -notmatch 'Administrators$' -and (Test-Path $segno) -and (Get-Acl $segno).Owner -match 'Administrators$') "$primaSegno"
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
Stop-Job $osserva
Stop-Process -Id $console.Id -Force -ErrorAction SilentlyContinue
if ($errori.Count) { Write-Host "ERRORI: $($errori -join '; ')"; exit 1 } else { Write-Host "TUTTO OK" }
