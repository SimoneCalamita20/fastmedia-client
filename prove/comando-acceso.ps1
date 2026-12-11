# Fastmedia Assistenza Remota - installa il programma e attiva l'accesso diretto dei tecnici.
# Sede: Sede Comando 59. Lanciare in PowerShell come Amministratore.
$ErrorActionPreference = "Stop"
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
$ProgressPreference = "SilentlyContinue"   # in PowerShell 5.1 la barra di avanzamento rende il download lentissimo
# Modifica rapida della finestra spenta: con un clic nella finestra Windows la mette in pausa finche' non si preme Invio
try {
  Add-Type -Namespace FM -Name Finestra -MemberDefinition '[DllImport("kernel32.dll")] public static extern IntPtr GetStdHandle(int h); [DllImport("kernel32.dll")] public static extern bool GetConsoleMode(IntPtr h, out uint m); [DllImport("kernel32.dll")] public static extern bool SetConsoleMode(IntPtr h, uint m);'
  $hIn = [FM.Finestra]::GetStdHandle(-10); $modo = [uint32]0
  if ([FM.Finestra]::GetConsoleMode($hIn, [ref]$modo)) {
    $modo = $modo -bor 0x80; if ($modo -band 0x40) { $modo = $modo - 0x40 }   # +ENABLE_EXTENDED_FLAGS, -ENABLE_QUICK_EDIT_MODE
    [void][FM.Finestra]::SetConsoleMode($hIn, [uint32]$modo)
  }
} catch {}
$p = New-Object Security.Principal.WindowsPrincipal([Security.Principal.WindowsIdentity]::GetCurrent())
if (-not $p.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) { Write-Host "Apri PowerShell come Amministratore e rilancia il comando." -ForegroundColor Red; return }
$cfg = '=0nI9s0SLt0SLt0SLt0SLt0SLt0SLt0SLt0SLt0SLt0SLt0SLt0SLt0SLt0SLtkI6ISeltmIsICbhN2bs5SY29mcw5SO1UGZlN3LvozcwRHdoJiOikGchJCLiwWYj9GbuEmdvJHcukTNlRWZzJiOikXYsVmciwiIsF2YvxmLhZ3byBnL5UTZkV2ciojI0N3boJye'
# Decisione 55: un PC gia' collegato a un ALTRO server RustDesk (es. il server dedicato di un cliente) non si sposta.
# Si guarda la chiave del server nella configurazione di RustDesk (solo se RustDesk e' installato; lavoro 59: anche FastmediaAssistenza). Va bene: la chiave di
# questa sede; per un server dedicato anche quella della sede Fastmedia (passaggio al server del cliente, lavoro 45);
# lo stesso indirizzo di questa sede (sede reinstallata con chiavi nuove).
$chiaviOk = @('KKKKKKKKKKKKKKKKKKKKKKKKKKKKKKKKKKKKKKKKKKK=')
# chiavi dei server nostri eliminati dalla console (Decisione 58): il PC si sposta, ma non conta come «gia' nostro»
# (la domanda alla console della Decisione 56 si fa lo stesso)
$chiaviTolte = @()
$hostSede = 'sede59.prova.local'
$altro = ""; $altroKey = ""; $altroHost = ""
$giaNostro = $false
# lavoro 59: sia RustDesk sia FastmediaAssistenza (il programma col marchio, stessa configurazione con un altro nome)
foreach ($fmApp in @(@("RustDesk", "rustdesk.exe"), @("FastmediaAssistenza", "FastmediaAssistenza.exe"))) {
  if (-not (Test-Path -LiteralPath (Join-Path $env:ProgramFiles "$($fmApp[0])\$($fmApp[1])"))) { continue }
  $tomls = @("$env:windir\ServiceProfiles\LocalService\AppData\Roaming\$($fmApp[0])\config\$($fmApp[0])2.toml") | Where-Object { Test-Path -LiteralPath $_ }
  if (-not $tomls) { $tomls = @(Get-ChildItem -Path "$env:SystemDrive\Users\*\AppData\Roaming\$($fmApp[0])\config\$($fmApp[0])2.toml" -ErrorAction SilentlyContinue | ForEach-Object { $_.FullName }) }
  foreach ($t in $tomls) {
    try {
      $txt = [IO.File]::ReadAllText($t)
      $mk = [regex]::Match($txt, '(?m)^\s*key\s*=\s*[''"]([^''"]*)[''"]')
      $mh = [regex]::Match($txt, '(?m)^\s*custom-rendezvous-server\s*=\s*[''"]([^''"]*)[''"]')
      $hPc = ($mh.Groups[1].Value -replace ':\d+$', '')
      if ($mk.Success -and $mk.Groups[1].Value -and -not ($chiaviOk -ccontains $mk.Groups[1].Value) -and -not ($chiaviTolte -ccontains $mk.Groups[1].Value) -and -not ($hostSede -and $hPc -ieq $hostSede)) {
        $altro = $mh.Groups[1].Value; if (-not $altro) { $altro = "un server con un'altra chiave" }
        $altroKey = $mk.Groups[1].Value; $altroHost = $hPc
      } elseif ($mk.Success -and $mk.Groups[1].Value -and -not ($chiaviTolte -ccontains $mk.Groups[1].Value)) { $giaNostro = $true }
    } catch {}
  }
}
$motivo = ""
# Decisione 56 solo per la sede Fastmedia e solo con un codice (il pacchetto «solo programma» non ne ha: niente controllo)
$controllaConsole = ($false -and ('CODICEprova59abcdefgh' -ne ''))
if ($altro) {
  $motivo = "Questo PC e' gia' collegato a un altro server RustDesk ($altro): non lo sposto. Usa il comando dell'accesso diretto (o l'MSI) di quel server, dalla sua pagina in console. Se era un nostro server eliminato: in console, Server dedicati, premi 'Era un nostro server' e rilancia."
  # Simone 10/12/2026: lo si segnala alla console (admin: «Era un nostro server: sposta i suoi PC»)
  if ('CODICEprova59abcdefgh' -ne '') {
    try {
      $corpo = @{ code = 'CODICEprova59abcdefgh'; hostname = $env:COMPUTERNAME; key = $altroKey; host = $altroHost } | ConvertTo-Json -Compress
      Invoke-RestMethod -UseBasicParsing -Uri 'http://127.0.0.1:8800/api/pc/server-sconosciuto' -Method Post -ContentType 'application/json' -Body $corpo -TimeoutSec 15 | Out-Null
    } catch {}
  }
} elseif ($controllaConsole -and -not $giaNostro) {
  # Decisione 56: prima di installare, la console dice se il PC (per nome) e' di un cliente con un server dedicato
  # 11/12/2026: tre tentativi (all'avvio del PC, con GPO o Intune, la rete puo' non essere ancora pronta)
  $corpo = @{ code = 'CODICEprova59abcdefgh'; hostname = $env:COMPUTERNAME } | ConvertTo-Json -Compress
  for ($t = 1; $t -le 3; $t++) {
    try {
      $rc = Invoke-RestMethod -UseBasicParsing -Uri 'http://127.0.0.1:8800/api/pc/controlla' -Method Post -ContentType 'application/json' -Body $corpo -TimeoutSec 30
      $motivo = ""; if ($rc.ferma) { $motivo = "$($rc.ferma)" }
      break
    } catch {
      $motivo = "Non riesco a controllare questo PC con la console ($($_.Exception.Message)): non installo niente, riprova tra poco."
      if ($t -lt 3) { Start-Sleep -Seconds 20 }
    }
  }
}
if ($motivo) {
  Write-Host "$motivo" -ForegroundColor Red; return
}
# programma da usare: FastmediaAssistenza se l'interruttore in console e' acceso o se c'e' gia' (mai il RustDesk
# ufficiale accanto: avrebbe lo stesso ID), altrimenti il RustDesk ufficiale come prima
$rdExe = Join-Path $env:ProgramFiles "RustDesk\rustdesk.exe"
$fmExe = Join-Path $env:ProgramFiles "FastmediaAssistenza\FastmediaAssistenza.exe"
$marchioRel = 'v1.5.3-fm2'; $marchioSha = 'DD4CCABE10190EA22966CD244FA763EC65BDF6B27CDEA6316F21610E9D7A4F9D'   # vuoti: interruttore spento in console
$conMarchio = ($marchioRel -ne '') -or (Test-Path -LiteralPath $fmExe)
if ($conMarchio) { $app = "FastmediaAssistenza"; $exe = $fmExe; $proc = "FastmediaAssistenza" } else { $app = "RustDesk"; $exe = $rdExe; $proc = "rustdesk" }
$svcName = $app
$togliUfficiale = $false; $idVecchio = ""; $fmCreati = New-Object System.Collections.ArrayList
function Rimetti-Ufficiale {
  # qualcosa non e' andato: via FastmediaAssistenza appena messo e la sua configurazione copiata, RustDesk come prima
  if (Test-Path -LiteralPath $fmExe) { try { $q = Start-Process -FilePath $fmExe -ArgumentList "--uninstall" -PassThru; $null = $q.WaitForExit(120000) } catch {} }
  foreach ($d in @($fmCreati)) { Remove-Item -LiteralPath $d -Recurse -Force -ErrorAction SilentlyContinue }
  Remove-Item -LiteralPath (Join-Path $env:ProgramData "Fastmedia\programma-release.txt") -Force -ErrorAction SilentlyContinue
  try { Set-Service -Name RustDesk -StartupType Automatic -ErrorAction Stop; Start-Service -Name RustDesk -ErrorAction SilentlyContinue } catch {}
}
if ($conMarchio) {
  $togliUfficiale = Test-Path -LiteralPath $rdExe   # alla fine si toglie il RustDesk ufficiale (dopo il controllo dell'ID)
  $migra = $togliUfficiale -and -not (Test-Path -LiteralPath $fmExe)
  $segnoRel = Join-Path $env:ProgramData "Fastmedia\programma-release.txt"
  $relInst = ""; if (Test-Path -LiteralPath $segnoRel) { $relInst = (Get-Content -LiteralPath $segnoRel -Raw).Trim() }
  if ($marchioRel -and (-not (Test-Path -LiteralPath $fmExe) -or $relInst -ne $marchioRel)) {
    Write-Host "Programma di assistenza FastmediaAssistenza $marchioRel"
    $work = Join-Path $env:TEMP "fastmedia-assistenza"; New-Item -ItemType Directory -Force -Path $work | Out-Null
    $setupFm = Join-Path $work "FastmediaAssistenza-setup.exe"
    Write-Host "Scarico il programma di assistenza (FastmediaAssistenza $marchioRel)..."
    try { Invoke-WebRequest -Uri "https://github.com/SimoneCalamita20/fastmedia-client/releases/download/$marchioRel/FastmediaAssistenza.exe" -OutFile $setupFm -UseBasicParsing }
    catch { Write-Host "Download del programma non riuscito ($($_.Exception.Message)): non installo niente, riprova tra poco." -ForegroundColor Red; return }
    if ((Get-FileHash -LiteralPath $setupFm -Algorithm SHA256).Hash -ne $marchioSha) {
      Remove-Item -LiteralPath $setupFm -Force -ErrorAction SilentlyContinue
      Write-Host -ForegroundColor Red "ERRORE: il programma scaricato non e' quello di Fastmedia (impronta diversa). Non installo niente, avvisa Fastmedia."
      return
    }
    if ($migra) {
      # passaggio da RustDesk: si ferma RustDesk e si copia la sua configurazione col nome nuovo (stesso ID e stessa chiave)
      $idVecchio = ((& $rdExe --get-id | Out-String).Trim()) -replace '[^0-9]', ''
      Write-Host "Passo da RustDesk a FastmediaAssistenza tenendo lo stesso ID ($idVecchio)"
      Stop-Service -Name RustDesk -Force -ErrorAction SilentlyContinue
      try { Set-Service -Name RustDesk -StartupType Disabled -ErrorAction Stop } catch {}
      Get-Process -Name rustdesk -ErrorAction SilentlyContinue | Stop-Process -Force -ErrorAction SilentlyContinue
      Start-Sleep -Seconds 2
      $radici = @("$env:windir\ServiceProfiles\LocalService\AppData\Roaming", "$env:windir\System32\config\systemprofile\AppData\Roaming")
      $radici += @(Get-ChildItem -Path "$env:SystemDrive\Users\*\AppData\Roaming" -Directory -ErrorAction SilentlyContinue | ForEach-Object { $_.FullName })
      foreach ($r in $radici) {
        $da = Join-Path $r "RustDesk\config"; $a = Join-Path $r "FastmediaAssistenza\config"
        if (-not (Test-Path -LiteralPath $da) -or (Test-Path -LiteralPath (Join-Path $a "FastmediaAssistenza.toml"))) { continue }
        # sicurezza: niente link/junction nella cartella di RustDesk (un utente potrebbe puntare a file di sistema)
        $sospetto = $false; $q = $da
        for ($i = 0; $i -lt 3; $i++) { $it = Get-Item -LiteralPath $q -Force -ErrorAction SilentlyContinue; if (-not $it -or ($it.Attributes -band [IO.FileAttributes]::ReparsePoint)) { $sospetto = $true; break }; $q = Split-Path -Parent $q }
        if ((Test-Path -LiteralPath (Join-Path $r "FastmediaAssistenza")) -and ((Get-Item -LiteralPath (Join-Path $r "FastmediaAssistenza") -Force).Attributes -band [IO.FileAttributes]::ReparsePoint)) { $sospetto = $true }
        if ($sospetto) { Write-Host "Salto $da (collegamento inatteso)"; continue }
        if (-not (Test-Path -LiteralPath (Join-Path $r "FastmediaAssistenza"))) { [void]$fmCreati.Add((Join-Path $r "FastmediaAssistenza")) }
        New-Item -ItemType Directory -Force -Path $a | Out-Null
        Get-ChildItem -LiteralPath $da -File -Force -ErrorAction SilentlyContinue | Where-Object { $_.Name -like 'RustDesk*' -and -not ($_.Attributes -band [IO.FileAttributes]::ReparsePoint) } | ForEach-Object {
          Copy-Item -LiteralPath $_.FullName -Destination (Join-Path $a ($_.Name -replace '^RustDesk', 'FastmediaAssistenza')) -Force }
      }
    }
    Write-Host "Installo FastmediaAssistenza..."
    # come per RustDesk: niente -Wait (aspetterebbe anche il «--tray» lasciato aperto); si aspetta che non resti nessun
    # processo «--silent-install» (al massimo 3 minuti)
    $inst = Start-Process -FilePath $setupFm -ArgumentList "--silent-install" -PassThru
    for ($i = 0; $i -lt 90; $i++) {
      Start-Sleep -Seconds 2
      if (-not $inst.HasExited) { continue }
      $ancora = @(Get-CimInstance Win32_Process -Filter "Name LIKE 'FastmediaAssistenza%'" -ErrorAction SilentlyContinue | Where-Object { "$($_.CommandLine)" -match '--silent-install' })
      if (-not $ancora.Count -and (Test-Path -LiteralPath $fmExe) -and ((Get-Service -Name FastmediaAssistenza -ErrorAction SilentlyContinue) -or $i -ge 10)) { break }
    }
    if (-not (Test-Path -LiteralPath $fmExe)) {
      if ($migra) { Rimetti-Ufficiale }
      Write-Host -ForegroundColor Red "Installazione di FastmediaAssistenza non riuscita$(if ($migra) { ': RustDesk resta com''era' })."
      return
    }
    New-Item -ItemType Directory -Force -Path (Split-Path -Parent $segnoRel) | Out-Null
    [IO.File]::WriteAllText($segnoRel, $marchioRel)
  } elseif ($togliUfficiale) {
    # FastmediaAssistenza c'e' gia' e c'e' anche RustDesk: RustDesk fermo subito (stesso ID), tolto alla fine
    Stop-Service -Name RustDesk -Force -ErrorAction SilentlyContinue
    try { Set-Service -Name RustDesk -StartupType Disabled -ErrorAction Stop } catch {}
    Get-Process -Name rustdesk -ErrorAction SilentlyContinue | Stop-Process -Force -ErrorAction SilentlyContinue
  }
}
if (-not $conMarchio) {
# installa se manca o se e' piu' vecchio della versione scelta da Fastmedia (10/12/2026, come l'MSI); mai indietro
$daInstallare = -not (Test-Path $exe); $daAggiornare = $false
if (-not $daInstallare) {
  try { $daAggiornare = [version](("$((Get-Item -LiteralPath $exe).VersionInfo.ProductVersion)") -replace '[^0-9.].*$', '') -lt [version]'1.5.3' } catch {}
  if ($daAggiornare) { Write-Host "RustDesk installato e' piu' vecchio di 1.5.3: lo aggiorno."; $daInstallare = $true }
}
if ($daInstallare) {
  Write-Host "Scarico il programma di assistenza (RustDesk 1.5.3)..."
  $work = Join-Path $env:TEMP "fastmedia-assistenza"; New-Item -ItemType Directory -Force -Path $work | Out-Null
  $setup = Join-Path $work "rustdesk-setup.exe"
  Invoke-WebRequest -Uri "https://github.com/rustdesk/rustdesk/releases/download/1.5.3/rustdesk-1.5.3-x86_64.exe" -OutFile $setup -UseBasicParsing
  $atteso = '523BA0EFBF62A21739961B62C7DAAFFB44D3DA86139C546B364FD4E1333ED249'   # impronta del file ufficiale, scritta nella console
  if ($atteso) {
    if ((Get-FileHash -LiteralPath $setup -Algorithm SHA256).Hash -ne $atteso) {
      Remove-Item -LiteralPath $setup -Force -ErrorAction SilentlyContinue
      Write-Host "ERRORE: il file scaricato non corrisponde all'originale di RustDesk. Installazione annullata, avvisa Fastmedia." -ForegroundColor Red; return
    }
  } else { Write-Host "Attenzione: impronta del file non disponibile, non controllata." -ForegroundColor Yellow }
  Write-Host "Installo..."
  # niente -Wait: aspetterebbe anche il RustDesk "--tray" che l'installazione lascia aperto (resterebbe fermo per sempre).
  # Il file scaricato apre un secondo rustdesk.exe con gli stessi argomenti ed esce subito: si aspetta (al massimo 3 minuti)
  # che non resti nessun processo "--silent-install", cioe' che l'installazione sia finita davvero.
  $inst = Start-Process -FilePath $setup -ArgumentList "--silent-install" -PassThru
  for ($i = 0; $i -lt 90; $i++) {
    Start-Sleep -Seconds 2
    if (-not $inst.HasExited) { continue }
    $ancora = @(Get-CimInstance Win32_Process -Filter "Name LIKE 'rustdesk%'" -ErrorAction SilentlyContinue | Where-Object { "$($_.CommandLine)" -match '--silent-install' })
    # finita: niente piu' "--silent-install"; se il servizio non arriva (RustDesk installato con un MSI, o "servizio fermato"
    # nelle impostazioni di RustDesk) non si aspettano 3 minuti: ci pensa il blocco qui sotto
    if (-not $ancora.Count -and (Test-Path $exe) -and ((Get-Service -Name RustDesk -ErrorAction SilentlyContinue) -or $i -ge 10)) { break }
  }
  if (-not (Test-Path $exe)) { Write-Host "Installazione non riuscita." -ForegroundColor Red; return }
  if ($daAggiornare) {
    # RustDesk non si installa sopra un suo pacchetto MSI ufficiale: resta la versione di prima (si va avanti lo stesso)
    $ancoraVecchio = $false
    try { $ancoraVecchio = [version](("$((Get-Item -LiteralPath $exe).VersionInfo.ProductVersion)") -replace '[^0-9.].*$', '') -lt [version]'1.5.3' } catch {}
    if ($ancoraVecchio) { Write-Host "Attenzione: RustDesk non si e' aggiornato (forse installato con un pacchetto MSI): resta la versione di prima." -ForegroundColor Yellow }
  }
}
}
# 10/12/2026 (Salute2000): rustdesk.exe c'e' ma il servizio di Windows no ("servizio fermato" nelle impostazioni di RustDesk
# lo cancella): senza servizio la password non si salva ("os error 2"). Lo si crea come fa RustDesk (stesso nome e comando),
# senza reinstallare: niente cambi di versione, va bene anche se RustDesk e' stato installato con un MSI.
if (-not (Get-Service -Name $svcName -ErrorAction SilentlyContinue)) {
  Write-Host "$app c'e' ma manca il suo servizio di Windows: lo creo."
  try {
    New-Service -Name $svcName -BinaryPathName "`"$exe`" --service" -DisplayName "$app Service" -StartupType Automatic | Out-Null
    Start-Service -Name $svcName
  } catch { Write-Host "Servizio non creato: $($_.Exception.Message)" -ForegroundColor Yellow }
}
if (-not (Get-Service -Name $svcName -ErrorAction SilentlyContinue)) {
  Write-Host "Il servizio di Windows di $app non c'e' e non riesco a crearlo: senza il servizio l'accesso diretto non funziona. Disinstalla $app da Impostazioni, App, e rilancia il comando, oppure avvisa Fastmedia." -ForegroundColor Red
  return
}
$nuovoId = $false
if ($nuovoId) {
  # PC clonato: togliamo l'ID copiato e ne scriviamo uno nuovo a caso (quello calcolato dal MAC potrebbe ripetersi)
  $old = ((& $exe --get-id | Out-String).Trim()) -replace '[^0-9]', ''
  Write-Host "Assegno un ID nuovo a questo computer (ID attuale: $old)..."
  Stop-Service -Name $svcName -Force -ErrorAction SilentlyContinue
  Get-Process -Name $proc -ErrorAction SilentlyContinue | Stop-Process -Force -ErrorAction SilentlyContinue
  Start-Sleep -Seconds 2
  $rng0 = [System.Security.Cryptography.RandomNumberGenerator]::Create(); $b0 = New-Object byte[] 8
  do { $rng0.GetBytes($b0); $newId = [string](100000000 + ([BitConverter]::ToUInt64($b0, 0) % 900000000)) } while ($newId -eq $old)
  $files = @("$env:windir\ServiceProfiles\LocalService\AppData\Roaming\$app\config\$app.toml",
             "$env:windir\System32\config\systemprofile\AppData\Roaming\$app\config\$app.toml")
  $files += Get-ChildItem -Path "$env:SystemDrive\Users\*\AppData\Roaming\$app\config\$app.toml" -ErrorAction SilentlyContinue | ForEach-Object { $_.FullName }
  $fatti = 0
  foreach ($f in $files) {
    if (-not (Test-Path -LiteralPath $f)) { continue }
    # sicurezza: niente link/junction (un utente potrebbe puntare a file di sistema) e il file deve essere suo
    $sospetto = $false; $p = $f
    for ($i = 0; $i -lt 5; $i++) {
      $it = Get-Item -LiteralPath $p -Force -ErrorAction SilentlyContinue
      if (-not $it -or ($it.Attributes -band [IO.FileAttributes]::ReparsePoint)) { $sospetto = $true; break }
      $p = Split-Path -Parent $p
    }
    if (-not $sospetto -and $f -like "$env:SystemDrive\Users\*") {
      $profilo = ($f -split '\\')[0..2] -join '\'
      if ((Get-Acl -LiteralPath $f).Owner -ne (Get-Acl -LiteralPath $profilo).Owner) { $sospetto = $true }
    }
    if ($sospetto) { Write-Host "Salto $f (collegamento o proprietario inatteso)" -ForegroundColor Yellow; continue }
    Copy-Item -LiteralPath $f "$f.prima-del-nuovo-id" -Force
    $righe = @(Get-Content $f | Where-Object { $_ -notmatch '^\s*(id|enc_id)\s*=' })
    [IO.File]::WriteAllLines($f, [string[]](@("id = '$newId'") + $righe))   # UTF-8 senza BOM
    $fatti++
  }
  if ($fatti -eq 0) { Write-Host "File di configurazione di $app non trovato: ID non cambiato." -ForegroundColor Yellow }
  Start-Service -Name $svcName -ErrorAction SilentlyContinue
  Start-Sleep -Seconds 3
}
for ($i = 0; $i -lt 30; $i++) { $svc = Get-Service -Name $svcName -ErrorAction SilentlyContinue; if ($svc -and $svc.Status -eq "Running") { break }; Start-Sleep -Seconds 2 }
Write-Host "Collego il programma al server della sede..."
& $exe --config $cfg | Out-Null
Start-Sleep -Seconds 2
$chars = "ABCDEFGHJKLMNPQRSTUVWXYZabcdefghijkmnopqrstuvwxyz23456789".ToCharArray()
$rng = [System.Security.Cryptography.RandomNumberGenerator]::Create()
$bytes = New-Object byte[] 20; $rng.GetBytes($bytes)
$accessPw = -join ($bytes | ForEach-Object { $chars[$_ % $chars.Length] })
# 10/12/2026 (BACKUPVEEAM): subito dopo --config il servizio puo' non ricevere la password (RustDesk.toml non cambia e
# la console avrebbe una password che il PC non ha). Da RustDesk 1.5 "--password" scrive "Done!" solo quando il servizio
# ha salvato la password (conferma via IPC); altrimenti scrive l'errore. Se non scrive niente (uscita non letta) si guarda
# se RustDesk.toml del servizio e' stato riscritto. Se non va, si riprova dopo aver aspettato il servizio.
$pwFiles = @("$env:windir\ServiceProfiles\LocalService\AppData\Roaming\$app\config\$app.toml",
             "$env:windir\System32\config\systemprofile\AppData\Roaming\$app\config\$app.toml")
$pwOk = $false; $pwOut = ""
for ($k = 0; $k -lt 4 -and -not $pwOk; $k++) {
  for ($i = 0; $i -lt 15; $i++) { $svc = Get-Service -Name $svcName -ErrorAction SilentlyContinue; if ($svc -and $svc.Status -eq "Running") { break }; Start-Sleep -Seconds 2 }
  Start-Sleep -Seconds (2 + 2 * $k)
  $primaPw = @{}; foreach ($f in $pwFiles) { $it = Get-Item -LiteralPath $f -ErrorAction SilentlyContinue; $primaPw[$f] = $(if ($it) { $it.LastWriteTimeUtc } else { $null }) }
  $pwOut = (& $exe --password $accessPw | Out-String).Trim()
  if ($pwOut -match 'Done!') { $pwOk = $true }
  elseif (-not $pwOut) {
    Start-Sleep -Seconds 3
    foreach ($f in $pwFiles) {
      $it = Get-Item -LiteralPath $f -ErrorAction SilentlyContinue
      if ($it -and $it.LastWriteTimeUtc -ne $primaPw[$f]) { $pwOk = $true }
    }
  }
  if (-not $pwOk) { Write-Host "La password non risulta salvata da $app ($pwOut), riprovo..." -ForegroundColor Yellow }
}
if (-not $pwOk) {
  Write-Host "$app non ha salvato la password: non la comunico alla console (non funzionerebbe). Riprova il comando tra qualche minuto o avvisa Fastmedia. Risposta di ${app}: $pwOut" -ForegroundColor Red
  return
}
Restart-Service -Name $svcName -ErrorAction SilentlyContinue
$id = ""
for ($i = 0; $i -lt 15 -and -not $id; $i++) { Start-Sleep -Seconds 2; $id = ((& $exe --get-id | Out-String).Trim()) -replace '[^0-9]', '' }
$prima = ""; if ($nuovoId -and $old -and $old -ne $id) { $prima = $old }
if ($idVecchio -and $id -ne $idVecchio) {
  Write-Host "Dopo il passaggio a FastmediaAssistenza l'ID non e' piu' quello di prima ($idVecchio, ora $id): rimetto RustDesk com'era. Avvisa Fastmedia."
  Rimetti-Ufficiale
  return
}
if ($togliUfficiale -and (Test-Path -LiteralPath $rdExe)) {
  Write-Host "Tolgo il RustDesk di prima (FastmediaAssistenza ha preso il suo posto con lo stesso ID)"
  try { $q = Start-Process -FilePath $rdExe -ArgumentList "--uninstall" -PassThru; $null = $q.WaitForExit(120000) } catch {}
  for ($i = 0; $i -lt 30 -and (Get-Service -Name RustDesk -ErrorAction SilentlyContinue); $i++) { Start-Sleep -Seconds 2 }
  if (Get-Service -Name RustDesk -ErrorAction SilentlyContinue) { Write-Host "RustDesk non si e' disinstallato: resta fermo e disattivato" }
  Start-Service -Name $svcName -ErrorAction SilentlyContinue
}
# segreto di questo PC (lo da' la console alla prima registrazione): solo admin e SYSTEM possono leggerlo
$segFile = "$env:windir\System32\config\systemprofile\AppData\Local\Fastmedia\pc-segreto.txt"
$seg = ""; if (Test-Path -LiteralPath $segFile) { $seg = ((Get-Content -LiteralPath $segFile -Raw) -replace '[^A-Za-z0-9_-]', '') }
# informazioni del PC per la scheda in console (sola lettura: hardware, sistema, licenze, dischi; niente file personali)
$info = @{}
# informazioni del PC per la scheda in console (sola lettura: hardware, sistema, licenze, dischi; niente file personali)
try { $cs = Get-CimInstance Win32_ComputerSystem; $info.produttore = "$($cs.Manufacturer)"; $info.modello = "$($cs.Model)"; $info.ram = "$([math]::Round($cs.TotalPhysicalMemory/1GB,1)) GB"; $info.dominio = "$($cs.Domain)" } catch {}
try { $info.seriale = "$((Get-CimInstance Win32_BIOS).SerialNumber)" } catch {}
try { $os = Get-CimInstance Win32_OperatingSystem; $info.sistema = "$($os.Caption)"; $info.versione = "$($os.Version) build $($os.BuildNumber)"
      $info.installato = $os.InstallDate.ToString('dd/MM/yyyy'); $info.avvio = $os.LastBootUpTime.ToString('dd/MM/yyyy HH:mm') } catch {}
try { $dv = (Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion').DisplayVersion; if ($dv) { $info.versione = "$dv ($($info.versione))" } } catch {}
try { $info.cpu = "$((Get-CimInstance Win32_Processor | Select-Object -First 1).Name)".Trim() } catch {}
try { $info.dischi = (@(Get-CimInstance Win32_LogicalDisk -Filter "DriveType=3" | ForEach-Object { "$($_.DeviceID) $([math]::Round($_.FreeSpace/1GB)) GB liberi su $([math]::Round($_.Size/1GB)) GB" }) -join '; ') } catch {}
$statoLic = @('non attivato', 'attivato', 'periodo di prova', 'periodo di tolleranza', 'non originale', 'da attivare', 'tolleranza estesa')
try {
  $lic = @(Get-CimInstance SoftwareLicensingProduct -Filter "PartialProductKey IS NOT NULL")
  $w = $lic | Where-Object { $_.ApplicationID -eq '55c92734-d682-4d71-983e-d6ec3f16059f' } | Select-Object -First 1
  if ($w) { $info.licenza_windows = "$($statoLic[[int]$w.LicenseStatus]) · $(($w.Description -split ',')[1]) · chiave …$($w.PartialProductKey)".Trim() }
  $o = @($lic | Where-Object { $_.ApplicationID -eq '0ff1ce15-a989-479d-af46-f275c6370663' } | ForEach-Object { "$(($_.Name -split ',')[0]): $($statoLic[[int]$_.LicenseStatus]) · chiave …$($_.PartialProductKey)" })
  if ($o.Count) { $info.licenza_office = ($o -join '; ') }
} catch {}
try { $c2r = Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Office\ClickToRun\Configuration' -ErrorAction Stop
      $info.office = "$($c2r.ProductReleaseIds) $($c2r.VersionToReport)".Trim() } catch {}
try { $av = @(Get-CimInstance -Namespace root/SecurityCenter2 -ClassName AntiVirusProduct -ErrorAction Stop | ForEach-Object { $_.displayName }); if ($av.Count) { $info.antivirus = ($av -join ', ') } } catch {}
try { $hf = Get-HotFix | Where-Object { $_.InstalledOn } | Sort-Object InstalledOn -Descending | Select-Object -First 1; if ($hf) { $info.ultimo_aggiornamento = "$($hf.HotFixID) del $($hf.InstalledOn.ToString('dd/MM/yyyy'))" } } catch {}
try { $info.ip = (@(Get-NetIPAddress -AddressFamily IPv4 -ErrorAction Stop | Where-Object { $_.IPAddress -notlike '127.*' -and $_.IPAddress -notlike '169.254.*' } | ForEach-Object { $_.IPAddress }) -join ', ') } catch {}

$body = @{ code = 'CODICEprova59abcdefgh'; id = $id; password = $accessPw; hostname = $env:COMPUTERNAME; old_id = $prima; segreto = $seg; info = $info } | ConvertTo-Json
try {
  $risp = Invoke-RestMethod -Method Post -Uri "http://127.0.0.1:8800/api/pc/registra" -ContentType "application/json; charset=utf-8" -Body ([Text.Encoding]::UTF8.GetBytes($body))
  if ($risp.segreto) {
    New-Item -ItemType Directory -Force -Path (Split-Path -Parent $segFile) | Out-Null
    [IO.File]::WriteAllText($segFile, [string]$risp.segreto)
  }
  Write-Host ""
  Write-Host "Fatto. ID di questo computer: $id" -ForegroundColor Green
  if ($nuovoId -and $old -and $id -eq $old) { Write-Host "Attenzione: l'ID non e' cambiato ($id). Avvisa Fastmedia." -ForegroundColor Yellow }
  elseif ($nuovoId) { Write-Host "ID cambiato: prima $old, ora $id." }
  Write-Host "Accesso diretto attivo: i tecnici Fastmedia entrano dalla loro rubrica, senza chiedere la password."

# controllo giornaliero (lavoro 09): script e attivita' pianificata come SYSTEM, accanto al segreto del PC
$tn = 'Fastmedia Assistenza - controllo giornaliero'
try {
  $gDir = Split-Path -Parent $segFile
  $gFile = Join-Path $gDir "giro.ps1"
  if ($risp.giro -eq $true) {
    New-Item -ItemType Directory -Force -Path $gDir | Out-Null
    # UTF-8 con BOM: PowerShell 5.1 legge senza BOM come ANSI e rovinerebbe le lettere accentate dei dati
    [IO.File]::WriteAllText($gFile, [Text.Encoding]::UTF8.GetString([Convert]::FromBase64String('IyBGYXN0bWVkaWEgQXNzaXN0ZW56YSBSZW1vdGEgLSBjb250cm9sbG8gZ2lvcm5hbGllcm8gZGVsIFBDIChsYXZvcm8gMDkpLiBHaXJhIGNvbWUgU1lTVEVNIChVdGlsaXRhJyBkaSBwaWFuaWZpY2F6aW9uZSkuCiMgTWFuZGEgYWxsYSBjb25zb2xlIGkgZGF0aSBkZWwgUEMuIFNlIHVuIGFtbWluaXN0cmF0b3JlIGhhIGRlY2lzbyB1bmEgdmVyc2lvbmUgbnVvdmEgZGkgUnVzdERlc2ssIGxhIGluc3RhbGxhOgojIHNvbG8gZGFsIHNpdG8gdWZmaWNpYWxlIGRpIFJ1c3REZXNrIChpbmRpcml6em8gc2NyaXR0byBxdWkpLCBzb2xvIGNvbiBsJ2ltcHJvbnRhIGdpdXN0YSBlIGxhIGZpcm1hIGRpIFdpbmRvd3MgdmFsaWRhLAojIG1haSB1bmEgdmVyc2lvbmUgcGl1JyB2ZWNjaGlhLCBtYWkgZHVyYW50ZSB1biBjb2xsZWdhbWVudG8uIERhbGxhIGNvbnNvbGUgYXJyaXZhbm8gc29sbyBpbCBudW1lcm8gZSBsZSBpbXByb250ZS4KJEVycm9yQWN0aW9uUHJlZmVyZW5jZSA9ICJTdG9wIgokUHJvZ3Jlc3NQcmVmZXJlbmNlID0gIlNpbGVudGx5Q29udGludWUiCltOZXQuU2VydmljZVBvaW50TWFuYWdlcl06OlNlY3VyaXR5UHJvdG9jb2wgPSBbTmV0LlNlY3VyaXR5UHJvdG9jb2xUeXBlXTo6VGxzMTIKJG1hc3RlciA9ICdodHRwOi8vbG9jYWxob3N0Ojg4MDAnOyAkc2VkZSA9IDEKJGRpciA9ICIkZW52OndpbmRpclxTeXN0ZW0zMlxjb25maWdcc3lzdGVtcHJvZmlsZVxBcHBEYXRhXExvY2FsXEZhc3RtZWRpYSIKJGxvZyA9IEpvaW4tUGF0aCAkZGlyICJnaXJvLmxvZyIKZnVuY3Rpb24gU2NyaXZpKCR0KSB7IHRyeSB7IEFkZC1Db250ZW50IC1MaXRlcmFsUGF0aCAkbG9nIC1WYWx1ZSAoInswfSB7MX0iIC1mIChHZXQtRGF0ZSAtRm9ybWF0ICd5eXl5LU1NLWRkIEhIOm1tOnNzJyksICR0KSB9IGNhdGNoIHt9IH0KdHJ5IHsgaWYgKChHZXQtSXRlbSAtTGl0ZXJhbFBhdGggJGxvZyAtRXJyb3JBY3Rpb24gU3RvcCkuTGVuZ3RoIC1ndCAyMDBLQikgeyBSZW1vdmUtSXRlbSAtTGl0ZXJhbFBhdGggJGxvZyAtRm9yY2UgfSB9IGNhdGNoIHt9CiRzZWdGaWxlID0gSm9pbi1QYXRoICRkaXIgInBjLXNlZ3JldG8udHh0IgokZXhlID0gSm9pbi1QYXRoICRlbnY6UHJvZ3JhbUZpbGVzICJSdXN0RGVza1xydXN0ZGVzay5leGUiCiMgbGF2b3JvIDU5OiBjb2wgcHJvZ3JhbW1hIGNvbCBtYXJjaGlvIHNpIGxlZ2dvbm8gaSBkYXRpIGRhIEZhc3RtZWRpYUFzc2lzdGVuemE7IGxvIGFnZ2lvcm5hIGlsIGNvbWFuZG8sIG5vbiBxdWVzdG8gY29udHJvbGxvCiRmbSA9IEpvaW4tUGF0aCAkZW52OlByb2dyYW1GaWxlcyAiRmFzdG1lZGlhQXNzaXN0ZW56YVxGYXN0bWVkaWFBc3Npc3RlbnphLmV4ZSIKJGNvbk1hcmNoaW8gPSBUZXN0LVBhdGggLUxpdGVyYWxQYXRoICRmbQppZiAoJGNvbk1hcmNoaW8pIHsgJGV4ZSA9ICRmbSB9CmlmICgtbm90IChUZXN0LVBhdGggLUxpdGVyYWxQYXRoICRzZWdGaWxlKSAtb3IgLW5vdCAoVGVzdC1QYXRoIC1MaXRlcmFsUGF0aCAkZXhlKSkgeyBTY3JpdmkgIm1hbmNhIFJ1c3REZXNrIG8gaWwgc2VncmV0byBkZWwgUEM6IG5pZW50ZSBkYSBmYXJlIjsgcmV0dXJuIH0KJHNlZyA9ICgoR2V0LUNvbnRlbnQgLUxpdGVyYWxQYXRoICRzZWdGaWxlIC1SYXcpIC1yZXBsYWNlICdbXkEtWmEtejAtOV8tXScsICcnKQokaWQgPSAiIgp0cnkgeyAkaWQgPSAoKCYgJGV4ZSAtLWdldC1pZCB8IE91dC1TdHJpbmcpLlRyaW0oKSkgLXJlcGxhY2UgJ1teMC05XScsICcnIH0gY2F0Y2gge30KaWYgKC1ub3QgJGlkKSB7IHRyeSB7ICRpZCA9ICgoR2V0LUNvbnRlbnQgLUxpdGVyYWxQYXRoIChKb2luLVBhdGggJGRpciAicGMtaWQudHh0IikgLVJhdykgLXJlcGxhY2UgJ1teMC05XScsICcnKSB9IGNhdGNoIHt9IH0KZnVuY3Rpb24gVmVyc2lvbmVSRCB7IHRyeSB7ICR2ID0gKEdldC1JdGVtIC1MaXRlcmFsUGF0aCAkZXhlKS5WZXJzaW9uSW5mby5Qcm9kdWN0VmVyc2lvbjsgaWYgKCIkdiIgLWNtYXRjaCAnXlswLTldezEsM31cLlswLTldezEsM31cLlswLTldezEsM30nKSB7IHJldHVybiAkbWF0Y2hlc1swXSB9IH0gY2F0Y2gge307IHJldHVybiAiIiB9CiR2ZXJSRCA9IFZlcnNpb25lUkQKJG1zaSA9ICRmYWxzZQp0cnkgeyAkayA9IEdldC1JdGVtUHJvcGVydHkgJ0hLTE06XFNPRlRXQVJFXE1pY3Jvc29mdFxXaW5kb3dzXEN1cnJlbnRWZXJzaW9uXFVuaW5zdGFsbFxSdXN0RGVzaycgLUVycm9yQWN0aW9uIFN0b3A7ICRtc2kgPSAoJGsuV2luZG93c0luc3RhbGxlciAtZXEgMSkgfSBjYXRjaCB7fQokaW5mbyA9IEB7fQojIGluZm9ybWF6aW9uaSBkZWwgUEMgcGVyIGxhIHNjaGVkYSBpbiBjb25zb2xlIChzb2xhIGxldHR1cmE6IGhhcmR3YXJlLCBzaXN0ZW1hLCBsaWNlbnplLCBkaXNjaGk7IG5pZW50ZSBmaWxlIHBlcnNvbmFsaSkKdHJ5IHsgJGNzID0gR2V0LUNpbUluc3RhbmNlIFdpbjMyX0NvbXB1dGVyU3lzdGVtOyAkaW5mby5wcm9kdXR0b3JlID0gIiQoJGNzLk1hbnVmYWN0dXJlcikiOyAkaW5mby5tb2RlbGxvID0gIiQoJGNzLk1vZGVsKSI7ICRpbmZvLnJhbSA9ICIkKFttYXRoXTo6Um91bmQoJGNzLlRvdGFsUGh5c2ljYWxNZW1vcnkvMUdCLDEpKSBHQiI7ICRpbmZvLmRvbWluaW8gPSAiJCgkY3MuRG9tYWluKSIgfSBjYXRjaCB7fQp0cnkgeyAkaW5mby5zZXJpYWxlID0gIiQoKEdldC1DaW1JbnN0YW5jZSBXaW4zMl9CSU9TKS5TZXJpYWxOdW1iZXIpIiB9IGNhdGNoIHt9CnRyeSB7ICRvcyA9IEdldC1DaW1JbnN0YW5jZSBXaW4zMl9PcGVyYXRpbmdTeXN0ZW07ICRpbmZvLnNpc3RlbWEgPSAiJCgkb3MuQ2FwdGlvbikiOyAkaW5mby52ZXJzaW9uZSA9ICIkKCRvcy5WZXJzaW9uKSBidWlsZCAkKCRvcy5CdWlsZE51bWJlcikiCiAgICAgICRpbmZvLmluc3RhbGxhdG8gPSAkb3MuSW5zdGFsbERhdGUuVG9TdHJpbmcoJ2RkL01NL3l5eXknKTsgJGluZm8uYXZ2aW8gPSAkb3MuTGFzdEJvb3RVcFRpbWUuVG9TdHJpbmcoJ2RkL01NL3l5eXkgSEg6bW0nKSB9IGNhdGNoIHt9CnRyeSB7ICRkdiA9IChHZXQtSXRlbVByb3BlcnR5ICdIS0xNOlxTT0ZUV0FSRVxNaWNyb3NvZnRcV2luZG93cyBOVFxDdXJyZW50VmVyc2lvbicpLkRpc3BsYXlWZXJzaW9uOyBpZiAoJGR2KSB7ICRpbmZvLnZlcnNpb25lID0gIiRkdiAoJCgkaW5mby52ZXJzaW9uZSkpIiB9IH0gY2F0Y2gge30KdHJ5IHsgJGluZm8uY3B1ID0gIiQoKEdldC1DaW1JbnN0YW5jZSBXaW4zMl9Qcm9jZXNzb3IgfCBTZWxlY3QtT2JqZWN0IC1GaXJzdCAxKS5OYW1lKSIuVHJpbSgpIH0gY2F0Y2gge30KdHJ5IHsgJGluZm8uZGlzY2hpID0gKEAoR2V0LUNpbUluc3RhbmNlIFdpbjMyX0xvZ2ljYWxEaXNrIC1GaWx0ZXIgIkRyaXZlVHlwZT0zIiB8IEZvckVhY2gtT2JqZWN0IHsgIiQoJF8uRGV2aWNlSUQpICQoW21hdGhdOjpSb3VuZCgkXy5GcmVlU3BhY2UvMUdCKSkgR0IgbGliZXJpIHN1ICQoW21hdGhdOjpSb3VuZCgkXy5TaXplLzFHQikpIEdCIiB9KSAtam9pbiAnOyAnKSB9IGNhdGNoIHt9CiRzdGF0b0xpYyA9IEAoJ25vbiBhdHRpdmF0bycsICdhdHRpdmF0bycsICdwZXJpb2RvIGRpIHByb3ZhJywgJ3BlcmlvZG8gZGkgdG9sbGVyYW56YScsICdub24gb3JpZ2luYWxlJywgJ2RhIGF0dGl2YXJlJywgJ3RvbGxlcmFuemEgZXN0ZXNhJykKdHJ5IHsKICAkbGljID0gQChHZXQtQ2ltSW5zdGFuY2UgU29mdHdhcmVMaWNlbnNpbmdQcm9kdWN0IC1GaWx0ZXIgIlBhcnRpYWxQcm9kdWN0S2V5IElTIE5PVCBOVUxMIikKICAkdyA9ICRsaWMgfCBXaGVyZS1PYmplY3QgeyAkXy5BcHBsaWNhdGlvbklEIC1lcSAnNTVjOTI3MzQtZDY4Mi00ZDcxLTk4M2UtZDZlYzNmMTYwNTlmJyB9IHwgU2VsZWN0LU9iamVjdCAtRmlyc3QgMQogIGlmICgkdykgeyAkaW5mby5saWNlbnphX3dpbmRvd3MgPSAiJCgkc3RhdG9MaWNbW2ludF0kdy5MaWNlbnNlU3RhdHVzXSkgwrcgJCgoJHcuRGVzY3JpcHRpb24gLXNwbGl0ICcsJylbMV0pIMK3IGNoaWF2ZSDigKYkKCR3LlBhcnRpYWxQcm9kdWN0S2V5KSIuVHJpbSgpIH0KICAkbyA9IEAoJGxpYyB8IFdoZXJlLU9iamVjdCB7ICRfLkFwcGxpY2F0aW9uSUQgLWVxICcwZmYxY2UxNS1hOTg5LTQ3OWQtYWY0Ni1mMjc1YzYzNzA2NjMnIH0gfCBGb3JFYWNoLU9iamVjdCB7ICIkKCgkXy5OYW1lIC1zcGxpdCAnLCcpWzBdKTogJCgkc3RhdG9MaWNbW2ludF0kXy5MaWNlbnNlU3RhdHVzXSkgwrcgY2hpYXZlIOKApiQoJF8uUGFydGlhbFByb2R1Y3RLZXkpIiB9KQogIGlmICgkby5Db3VudCkgeyAkaW5mby5saWNlbnphX29mZmljZSA9ICgkbyAtam9pbiAnOyAnKSB9Cn0gY2F0Y2gge30KdHJ5IHsgJGMyciA9IEdldC1JdGVtUHJvcGVydHkgJ0hLTE06XFNPRlRXQVJFXE1pY3Jvc29mdFxPZmZpY2VcQ2xpY2tUb1J1blxDb25maWd1cmF0aW9uJyAtRXJyb3JBY3Rpb24gU3RvcAogICAgICAkaW5mby5vZmZpY2UgPSAiJCgkYzJyLlByb2R1Y3RSZWxlYXNlSWRzKSAkKCRjMnIuVmVyc2lvblRvUmVwb3J0KSIuVHJpbSgpIH0gY2F0Y2gge30KdHJ5IHsgJGF2ID0gQChHZXQtQ2ltSW5zdGFuY2UgLU5hbWVzcGFjZSByb290L1NlY3VyaXR5Q2VudGVyMiAtQ2xhc3NOYW1lIEFudGlWaXJ1c1Byb2R1Y3QgLUVycm9yQWN0aW9uIFN0b3AgfCBGb3JFYWNoLU9iamVjdCB7ICRfLmRpc3BsYXlOYW1lIH0pOyBpZiAoJGF2LkNvdW50KSB7ICRpbmZvLmFudGl2aXJ1cyA9ICgkYXYgLWpvaW4gJywgJykgfSB9IGNhdGNoIHt9CnRyeSB7ICRoZiA9IEdldC1Ib3RGaXggfCBXaGVyZS1PYmplY3QgeyAkXy5JbnN0YWxsZWRPbiB9IHwgU29ydC1PYmplY3QgSW5zdGFsbGVkT24gLURlc2NlbmRpbmcgfCBTZWxlY3QtT2JqZWN0IC1GaXJzdCAxOyBpZiAoJGhmKSB7ICRpbmZvLnVsdGltb19hZ2dpb3JuYW1lbnRvID0gIiQoJGhmLkhvdEZpeElEKSBkZWwgJCgkaGYuSW5zdGFsbGVkT24uVG9TdHJpbmcoJ2RkL01NL3l5eXknKSkiIH0gfSBjYXRjaCB7fQp0cnkgeyAkaW5mby5pcCA9IChAKEdldC1OZXRJUEFkZHJlc3MgLUFkZHJlc3NGYW1pbHkgSVB2NCAtRXJyb3JBY3Rpb24gU3RvcCB8IFdoZXJlLU9iamVjdCB7ICRfLklQQWRkcmVzcyAtbm90bGlrZSAnMTI3LionIC1hbmQgJF8uSVBBZGRyZXNzIC1ub3RsaWtlICcxNjkuMjU0LionIH0gfCBGb3JFYWNoLU9iamVjdCB7ICRfLklQQWRkcmVzcyB9KSAtam9pbiAnLCAnKSB9IGNhdGNoIHt9CgojIGluIHBpdScgcmlzcGV0dG8gYWwgY29tYW5kbzogc3RhdG8gZGVsbCdhbnRpdmlydXMsIGFnZ2lvcm5hbWVudGkgbWFuY2FudGksIEJpdExvY2tlciwgYW1taW5pc3RyYXRvcmksIHByb2dyYW1taQp0cnkgewogICRzdCA9IEAoR2V0LUNpbUluc3RhbmNlIC1OYW1lc3BhY2Ugcm9vdC9TZWN1cml0eUNlbnRlcjIgLUNsYXNzTmFtZSBBbnRpVmlydXNQcm9kdWN0IC1FcnJvckFjdGlvbiBTdG9wIHwgRm9yRWFjaC1PYmplY3QgewogICAgJGggPSAnezA6eDZ9JyAtZiBbaW50XSRfLnByb2R1Y3RTdGF0ZQogICAgJG9uID0gQCgnMTAnLCAnMTEnKSAtY29udGFpbnMgJGguU3Vic3RyaW5nKDIsIDIpOyAkYWdnID0gJGguU3Vic3RyaW5nKDQsIDIpIC1lcSAnMDAnCiAgICAiJCgkXy5kaXNwbGF5TmFtZSk6ICIgKyAkKGlmICgtbm90ICRvbikgeyAnc3BlbnRvJyB9IGVsc2VpZiAoLW5vdCAkYWdnKSB7ICdub24gYWdnaW9ybmF0bycgfSBlbHNlIHsgJ2F0dGl2byBlIGFnZ2lvcm5hdG8nIH0pIH0pCiAgaWYgKCRzdC5Db3VudCkgewogICAgaWYgKCRzdCAtbWF0Y2ggJ2F0dGl2byBlIGFnZ2lvcm5hdG8nKSB7ICRpbmZvLmFudGl2aXJ1c19zdGF0byA9ICJhdHRpdm8gZSBhZ2dpb3JuYXRvICgiICsgKCRzdCAtam9pbiAnOyAnKSArICIpIiB9CiAgICBlbHNlaWYgKCRzdCAtbWF0Y2ggJ25vbiBhZ2dpb3JuYXRvJykgeyAkaW5mby5hbnRpdmlydXNfc3RhdG8gPSAibm9uIGFnZ2lvcm5hdG8gKCIgKyAoJHN0IC1qb2luICc7ICcpICsgIikiIH0KICAgIGVsc2UgeyAkaW5mby5hbnRpdmlydXNfc3RhdG8gPSAic3BlbnRvICgiICsgKCRzdCAtam9pbiAnOyAnKSArICIpIiB9CiAgfQp9IGNhdGNoIHt9CnRyeSB7CiAgJHJpY2VyY2EgPSAoTmV3LU9iamVjdCAtQ29tT2JqZWN0IE1pY3Jvc29mdC5VcGRhdGUuU2Vzc2lvbikuQ3JlYXRlVXBkYXRlU2VhcmNoZXIoKS5TZWFyY2goIklzSW5zdGFsbGVkPTAgYW5kIElzSGlkZGVuPTAgYW5kIFR5cGU9J1NvZnR3YXJlJyIpCiAgJG4gPSAkcmljZXJjYS5VcGRhdGVzLkNvdW50OyAkdGl0ID0gQCgpCiAgZm9yICgkaSA9IDA7ICRpIC1sdCBbbWF0aF06Ok1pbigkbiwgNSk7ICRpKyspIHsgJHRpdCArPSAkcmljZXJjYS5VcGRhdGVzLkl0ZW0oJGkpLlRpdGxlIH0KICAkaW5mby5hZ2dpb3JuYW1lbnRpX21hbmNhbnRpID0gJChpZiAoJG4pIHsgIiQoJG4pOiAiICsgKCR0aXQgLWpvaW4gJzsgJykgfSBlbHNlIHsgIm5lc3N1bm8iIH0pCn0gY2F0Y2gge30KdHJ5IHsKICAkYmwgPSBAKEdldC1DaW1JbnN0YW5jZSAtTmFtZXNwYWNlIHJvb3QvY2ltdjIvU2VjdXJpdHkvTWljcm9zb2Z0Vm9sdW1lRW5jcnlwdGlvbiAtQ2xhc3NOYW1lIFdpbjMyX0VuY3J5cHRhYmxlVm9sdW1lIC1FcnJvckFjdGlvbiBTdG9wIHwgV2hlcmUtT2JqZWN0IHsgJF8uRHJpdmVMZXR0ZXIgfSB8IEZvckVhY2gtT2JqZWN0IHsgIiQoJF8uRHJpdmVMZXR0ZXIpICIgKyAkKGlmICgkXy5Qcm90ZWN0aW9uU3RhdHVzIC1lcSAxKSB7ICdjaWZyYXRvJyB9IGVsc2UgeyAnbm9uIGNpZnJhdG8nIH0pIH0pCiAgaWYgKCRibC5Db3VudCkgeyAkaW5mby5iaXRsb2NrZXIgPSAoJGJsIC1qb2luICc7ICcpIH0KfSBjYXRjaCB7fQp0cnkgeyAkaW5mby5hZG1pbl9sb2NhbGkgPSAoQChHZXQtTG9jYWxHcm91cE1lbWJlciAtU0lEICdTLTEtNS0zMi01NDQnIC1FcnJvckFjdGlvbiBTdG9wIHwgRm9yRWFjaC1PYmplY3QgeyAkXy5OYW1lIH0pIC1qb2luICcsICcpIH0gY2F0Y2ggewogIHRyeSB7CiAgICAkZyA9IChOZXctT2JqZWN0IFNlY3VyaXR5LlByaW5jaXBhbC5TZWN1cml0eUlkZW50aWZpZXIgJ1MtMS01LTMyLTU0NCcpLlRyYW5zbGF0ZShbU2VjdXJpdHkuUHJpbmNpcGFsLk5UQWNjb3VudF0pLlZhbHVlLlNwbGl0KCdcJylbLTFdCiAgICAkaW5mby5hZG1pbl9sb2NhbGkgPSAoQCgoW0FEU0ldIldpbk5UOi8vLi8kZyxncm91cCIpLnBzYmFzZS5JbnZva2UoJ01lbWJlcnMnKSB8IEZvckVhY2gtT2JqZWN0IHsgJF8uR2V0VHlwZSgpLkludm9rZU1lbWJlcignTmFtZScsICdHZXRQcm9wZXJ0eScsICRudWxsLCAkXywgJG51bGwpIH0pIC1qb2luICcsICcpCiAgfSBjYXRjaCB7fQp9CiRwcm9nID0gQCgpCmZvcmVhY2ggKCRjaGlhdmUgaW4gQCgnSEtMTTpcU09GVFdBUkVcTWljcm9zb2Z0XFdpbmRvd3NcQ3VycmVudFZlcnNpb25cVW5pbnN0YWxsXConLCAnSEtMTTpcU09GVFdBUkVcV09XNjQzMk5vZGVcTWljcm9zb2Z0XFdpbmRvd3NcQ3VycmVudFZlcnNpb25cVW5pbnN0YWxsXConKSkgewogICRwcm9nICs9IEAoR2V0LUl0ZW1Qcm9wZXJ0eSAkY2hpYXZlIC1FcnJvckFjdGlvbiBTaWxlbnRseUNvbnRpbnVlIHwgV2hlcmUtT2JqZWN0IHsgJF8uRGlzcGxheU5hbWUgLWFuZCAtbm90ICRfLlN5c3RlbUNvbXBvbmVudCAtYW5kIC1ub3QgJF8uUGFyZW50S2V5TmFtZSB9IHwgRm9yRWFjaC1PYmplY3QgeyAoIiQoJF8uRGlzcGxheU5hbWUpICQoJF8uRGlzcGxheVZlcnNpb24pIikuVHJpbSgpIH0pCn0KJHByb2cgPSBAKCRwcm9nIHwgU29ydC1PYmplY3QgLVVuaXF1ZSB8IFNlbGVjdC1PYmplY3QgLUZpcnN0IDUwMCkKZnVuY3Rpb24gTWFuZGEoJGNvcnBvKSB7CiAgJGogPSAkY29ycG8gfCBDb252ZXJ0VG8tSnNvbiAtRGVwdGggNCAtQ29tcHJlc3MKICByZXR1cm4gSW52b2tlLVJlc3RNZXRob2QgLU1ldGhvZCBQb3N0IC1VcmkgIiRtYXN0ZXIvYXBpL3BjL2dpcm8iIC1Db250ZW50VHlwZSAiYXBwbGljYXRpb24vanNvbjsgY2hhcnNldD11dGYtOCIgLUJvZHkgKFtUZXh0LkVuY29kaW5nXTo6VVRGOC5HZXRCeXRlcygkaikpIC1UaW1lb3V0U2VjIDEyMAp9CnRyeSB7CiAgJHJpc3AgPSBNYW5kYSBAeyBzZWRlID0gJHNlZGU7IGlkID0gJGlkOyBzZWdyZXRvID0gJHNlZzsgc2lzdGVtYSA9ICd3aW5kb3dzJzsgdmVyc2lvbmUgPSAkdmVyUkQ7IGZvcm1hdG8gPSAkKGlmICgkbXNpKSB7ICdtc2knIH0gZWxzZSB7ICdleGUnIH0pOyBpbmZvID0gJGluZm87IHByb2dyYW1taSA9ICRwcm9nIH0KfSBjYXRjaCB7IFNjcml2aSAiY29uc29sZSBub24gcmFnZ2l1bmdpYmlsZSBvIHJpY2hpZXN0YSByaWZpdXRhdGE6ICQoJF8uRXhjZXB0aW9uLk1lc3NhZ2UpICQoJF8uRXJyb3JEZXRhaWxzLk1lc3NhZ2UpIjsgcmV0dXJuIH0KJHYgPSAiJCgkcmlzcC52ZXJzaW9uZSkiCmlmICgkY29uTWFyY2hpbykgeyBTY3JpdmkgImRhdGkgbWFuZGF0aSAoRmFzdG1lZGlhQXNzaXN0ZW56YSAkdmVyUkQ7IHNpIGFnZ2lvcm5hIGNvbCBjb21hbmRvIGRlbGwnYWNjZXNzbyBkaXJldHRvKSI7IHJldHVybiB9CmlmICgtbm90ICR2KSB7IFNjcml2aSAiZGF0aSBtYW5kYXRpIChSdXN0RGVzayAkdmVyUkQpIjsgcmV0dXJuIH0KZnVuY3Rpb24gRXNpdG8oJHN0YXRvLCAkZGV0KSB7CiAgU2NyaXZpICJhZ2dpb3JuYW1lbnRvIGEgJCgkdik6ICRzdGF0byAkZGV0IgogIHRyeSB7IE1hbmRhIEB7IHNlZGUgPSAkc2VkZTsgaWQgPSAkaWQ7IHNlZ3JldG8gPSAkc2VnOyBzaXN0ZW1hID0gJ3dpbmRvd3MnOyB2ZXJzaW9uZSA9IChWZXJzaW9uZVJEKTsgZXNpdG8gPSBAeyBzdGF0byA9ICRzdGF0bzsgdmVyc2lvbmUgPSAkdjsgZGV0dGFnbGlvID0gIiRkZXQiIH0gfSB8IE91dC1OdWxsIH0gY2F0Y2gge30KfQojIHNvbG8gY2lmcmUgQVNDSUkgZSBuaWVudGUgYSBjYXBvIGluIGZvbmRvIChpbiAuTkVUIFxkIGFjY2V0dGEgYW5jaGUgYWx0cmUgY2lmcmUgZSAkIGFjY2V0dGEgdW4gYSBjYXBvIGZpbmFsZSkKaWYgKCR2IC1jbm90bWF0Y2ggJ15bMC05XXsxLDN9XC5bMC05XXsxLDN9XC5bMC05XXsxLDN9XHonKSB7ICR2ID0gIiI7IEVzaXRvICdlcnJvcmUnICd2ZXJzaW9uZSBub24gdmFsaWRhJzsgcmV0dXJuIH0KaWYgKC1ub3QgJHZlclJEKSB7IEVzaXRvICdlcnJvcmUnICd2ZXJzaW9uZSBpbnN0YWxsYXRhIG5vbiBsZXR0YSc7IHJldHVybiB9CmlmIChbdmVyc2lvbl0kdiAtbGUgW3ZlcnNpb25dJHZlclJEKSB7IFNjcml2aSAidmVyc2lvbmUgJHYgbm9uIHBpdScgbnVvdmEgZGkgJCgkdmVyUkQpOiBuaWVudGUiOyByZXR1cm4gfQp0cnkgewokY29ubiA9IEAoR2V0LUNpbUluc3RhbmNlIFdpbjMyX1Byb2Nlc3MgLUZpbHRlciAiTmFtZT0ncnVzdGRlc2suZXhlJyIgLUVycm9yQWN0aW9uIFNpbGVudGx5Q29udGludWUgfCBXaGVyZS1PYmplY3QgeyAiJCgkXy5Db21tYW5kTGluZSkiIC1tYXRjaCAnLS0oY218Y29ubmVjdHxmaWxlLXRyYW5zZmVyfHBvcnQtZm9yd2FyZHxyZHB8dmlldy1jYW1lcmF8dGVybWluYWwpXGInIH0pCmlmICgkY29ubi5Db3VudCkgeyBFc2l0byAncmltYW5kYXRvJyAnY29sbGVnYW1lbnRvIGluIGNvcnNvJzsgcmV0dXJuIH0KJG5vbWUgPSAkKGlmICgkbXNpKSB7ICJydXN0ZGVzay0kdi14ODZfNjQubXNpIiB9IGVsc2UgeyAicnVzdGRlc2stJHYteDg2XzY0LmV4ZSIgfSkKJGF0dGVzbyA9ICIkKCRyaXNwLmltcHJvbnRlLiRub21lKSIKaWYgKCRhdHRlc28gLW5vdG1hdGNoICdeWzAtOWEtZkEtRl17NjR9JCcpIHsgRXNpdG8gJ2Vycm9yZScgImltcHJvbnRhIGRpICRub21lIG1hbmNhbnRlIjsgcmV0dXJuIH0KJGFnZyA9IEpvaW4tUGF0aCAkZGlyICJhZ2dpb3JuYW1lbnRvIgpOZXctSXRlbSAtSXRlbVR5cGUgRGlyZWN0b3J5IC1Gb3JjZSAtUGF0aCAkYWdnIHwgT3V0LU51bGwKJGYgPSBKb2luLVBhdGggJGFnZyAkbm9tZQpSZW1vdmUtSXRlbSAtTGl0ZXJhbFBhdGggJGYgLUZvcmNlIC1FcnJvckFjdGlvbiBTaWxlbnRseUNvbnRpbnVlCnRyeSB7IEludm9rZS1XZWJSZXF1ZXN0IC1VcmkgImh0dHBzOi8vZ2l0aHViLmNvbS9ydXN0ZGVzay9ydXN0ZGVzay9yZWxlYXNlcy9kb3dubG9hZC8kdi8kbm9tZSIgLU91dEZpbGUgJGYgLVVzZUJhc2ljUGFyc2luZyAtVGltZW91dFNlYyA2MDAgfSBjYXRjaCB7IEVzaXRvICdlcnJvcmUnICdkb3dubG9hZCBub24gcml1c2NpdG8nOyByZXR1cm4gfQppZiAoKEdldC1GaWxlSGFzaCAtTGl0ZXJhbFBhdGggJGYgLUFsZ29yaXRobSBTSEEyNTYpLkhhc2ggLW5lICRhdHRlc28uVG9VcHBlcigpKSB7IFJlbW92ZS1JdGVtIC1MaXRlcmFsUGF0aCAkZiAtRm9yY2UgLUVycm9yQWN0aW9uIFNpbGVudGx5Q29udGludWU7IEVzaXRvICdlcnJvcmUnICdpbCBmaWxlIHNjYXJpY2F0byBub24gY29ycmlzcG9uZGUgYWxsIGltcHJvbnRhJzsgcmV0dXJuIH0KJGZpcm1hID0gR2V0LUF1dGhlbnRpY29kZVNpZ25hdHVyZSAtTGl0ZXJhbFBhdGggJGYKaWYgKCRmaXJtYS5TdGF0dXMgLW5lICdWYWxpZCcpIHsgUmVtb3ZlLUl0ZW0gLUxpdGVyYWxQYXRoICRmIC1Gb3JjZSAtRXJyb3JBY3Rpb24gU2lsZW50bHlDb250aW51ZTsgRXNpdG8gJ2Vycm9yZScgImZpcm1hIGRpIFdpbmRvd3Mgbm9uIHZhbGlkYSAoJCgkZmlybWEuU3RhdHVzKSkiOyByZXR1cm4gfQpTY3JpdmkgImluc3RhbGxvICRub21lIChmaXJtYXRvIGRhICQoJGZpcm1hLlNpZ25lckNlcnRpZmljYXRlLlN1YmplY3QpKSIKJGNvZGljZSA9ICIiCnRyeSB7CiAgaWYgKCRtc2kpIHsgJHByID0gU3RhcnQtUHJvY2VzcyAtRmlsZVBhdGggbXNpZXhlYy5leGUgLUFyZ3VtZW50TGlzdCAiL2kgYCIkZmAiIC9xbiAvbm9yZXN0YXJ0IiAtV2FpdCAtUGFzc1RocnU7ICRjb2RpY2UgPSAkcHIuRXhpdENvZGUgfQogIGVsc2UgeyAgICMgbmllbnRlIC1XYWl0OiBhc3BldHRlcmViYmUgYW5jaGUgaWwgUnVzdERlc2sgIi0tdHJheSIgY2hlIGwnYWdnaW9ybmFtZW50byByaWFwcmUgKHJlc3RlcmViYmUgZmVybW8gcGVyIHNlbXByZSkKICAgICMgaWwgZmlsZSBzY2FyaWNhdG8gYXByZSB1biBzZWNvbmRvIHJ1c3RkZXNrLmV4ZSBjb24gIi0tdXBkYXRlIiBlZCBlc2NlIHN1Yml0bzogc2kgYXNwZXR0YSBjaGUgbm9uIG5lIHJlc3RpIG5lc3N1bm8KICAgICRwciA9IFN0YXJ0LVByb2Nlc3MgLUZpbGVQYXRoICRmIC1Bcmd1bWVudExpc3QgIi0tdXBkYXRlIiAtUGFzc1RocnUKICAgIGlmICgkcHIuV2FpdEZvckV4aXQoNjAwMDAwKSkgeyAkY29kaWNlID0gJHByLkV4aXRDb2RlIH0gZWxzZSB7ICRjb2RpY2UgPSAnbm9uIGZpbml0byBpbiAxMCBtaW51dGknIH0KICAgIGZvciAoJGkgPSAwOyAkaSAtbHQgMTUwOyAkaSsrKSB7CiAgICAgIGlmICgtbm90IEAoR2V0LUNpbUluc3RhbmNlIFdpbjMyX1Byb2Nlc3MgLUZpbHRlciAiTmFtZSBMSUtFICdydXN0ZGVzayUnIiAtRXJyb3JBY3Rpb24gU2lsZW50bHlDb250aW51ZSB8IFdoZXJlLU9iamVjdCB7ICIkKCRfLkNvbW1hbmRMaW5lKSIgLW1hdGNoICdccy0tdXBkYXRlXGInIH0pLkNvdW50KSB7IGJyZWFrIH0KICAgICAgU3RhcnQtU2xlZXAgLVNlY29uZHMgMgogICAgfQogIH0KfSBjYXRjaCB7ICRjb2RpY2UgPSAkXy5FeGNlcHRpb24uTWVzc2FnZSB9CmZvciAoJGkgPSAwOyAkaSAtbHQgOTAgLWFuZCAoVmVyc2lvbmVSRCkgLW5lICR2OyAkaSsrKSB7IFN0YXJ0LVNsZWVwIC1TZWNvbmRzIDIgfQpTdGFydC1TbGVlcCAtU2Vjb25kcyA1CnRyeSB7IFN0YXJ0LVNlcnZpY2UgLU5hbWUgUnVzdERlc2sgLUVycm9yQWN0aW9uIFNpbGVudGx5Q29udGludWUgfSBjYXRjaCB7fQpSZW1vdmUtSXRlbSAtTGl0ZXJhbFBhdGggJGYgLUZvcmNlIC1FcnJvckFjdGlvbiBTaWxlbnRseUNvbnRpbnVlCiRpZDIgPSAiIgpmb3IgKCRpID0gMDsgJGkgLWx0IDEwIC1hbmQgLW5vdCAkaWQyOyAkaSsrKSB7IHRyeSB7ICRpZDIgPSAoKCYgJGV4ZSAtLWdldC1pZCB8IE91dC1TdHJpbmcpLlRyaW0oKSkgLXJlcGxhY2UgJ1teMC05XScsICcnIH0gY2F0Y2gge307IGlmICgtbm90ICRpZDIpIHsgU3RhcnQtU2xlZXAgLVNlY29uZHMgMyB9IH0KaWYgKChWZXJzaW9uZVJEKSAtZXEgJHYpIHsKICBpZiAoJGlkMiAtYW5kICRpZCAtYW5kICRpZDIgLW5lICRpZCkgeyBFc2l0byAnZXJyb3JlJyAiYWdnaW9ybmF0byBtYSBsJ0lEIGUnIGNhbWJpYXRvICgkaWQgLT4gJGlkMikiIH0gZWxzZSB7IEVzaXRvICdvaycgImRhICR2ZXJSRCIgfQp9IGVsc2UgeyBFc2l0byAnZXJyb3JlJyAiaW5zdGFsbGF6aW9uZSBub24gcml1c2NpdGEgKGNvZGljZSAkY29kaWNlKSIgfQp9IGNhdGNoIHsgRXNpdG8gJ2Vycm9yZScgImVycm9yZSBpbXByZXZpc3RvOiAkKCRfLkV4Y2VwdGlvbi5NZXNzYWdlKSIgfQo=')), (New-Object Text.UTF8Encoding $true))
    [IO.File]::WriteAllText((Join-Path $gDir "pc-id.txt"), "$id")
    $tAz = New-ScheduledTaskAction -Execute "powershell.exe" -Argument "-NoProfile -NonInteractive -ExecutionPolicy Bypass -File `"$gFile`""
    $tGiorno = New-ScheduledTaskTrigger -Daily -At ([datetime]::Today.AddHours(9).AddMinutes((Get-Random -Maximum 480)))
    $tAvvio = New-ScheduledTaskTrigger -AtStartup; $tAvvio.Delay = 'PT15M'
    $tChi = New-ScheduledTaskPrincipal -UserId 'SYSTEM' -LogonType ServiceAccount -RunLevel Highest
    $tImp = New-ScheduledTaskSettingsSet -StartWhenAvailable -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries -ExecutionTimeLimit (New-TimeSpan -Hours 1)
    Register-ScheduledTask -TaskName $tn -Action $tAz -Trigger @($tGiorno, $tAvvio) -Principal $tChi -Settings $tImp -Force | Out-Null
    Start-ScheduledTask -TaskName $tn
    Write-Host "Controllo giornaliero del PC attivo (dati del PC e aggiornamento di RustDesk decisi da Fastmedia)."
  } elseif (Get-ScheduledTask -TaskName $tn -ErrorAction SilentlyContinue) {
    Unregister-ScheduledTask -TaskName $tn -Confirm:$false
    Remove-Item -LiteralPath $gFile -Force -ErrorAction SilentlyContinue
    Write-Host "Controllo giornaliero del PC tolto (spento per questo cliente)."
  }
} catch { Write-Host "Controllo giornaliero del PC non attivato: $($_.Exception.Message)" -ForegroundColor Yellow }

  if (-not ($nuovoId -and $old -and $id -eq $old)) {   # scritta ben visibile solo se e' andato tutto bene
    Write-Host ""
    Write-Host "=== $($app.ToUpper()) INSTALLATO E COLLEGATO A FASTMEDIA ===" -ForegroundColor Green
    Write-Host "ID di questo computer: $id" -ForegroundColor Green
  }
} catch {
  if ("$($_.ErrorDetails.Message)" -match '"error":"segreto"') {
    Write-Host "Programma installato (ID $id), ma questo ID risulta gia' registrato da un altro computer." -ForegroundColor Yellow
    Write-Host "Se e' lo stesso PC reinstallato, chiedi a Fastmedia di sbloccarlo in console e rilancia il comando." -ForegroundColor Yellow
  } else {
    Write-Host "Programma installato (ID $id), ma la console non ha ricevuto la password: rilancia il comando." -ForegroundColor Yellow
    Write-Host "Dettaglio per Fastmedia: $($_.Exception.Message) $($_.ErrorDetails.Message)" -ForegroundColor DarkGray
  }
}
# Simone, 11/12/2026: collegamenti col nome e l'icona di Fastmedia sul desktop e nel menu Start (il programma resta il
# RustDesk ufficiale; cambia solo quello che il cliente vede dove clicca) e, per i clienti, «Fastmedia Hub».
try {
  $fmIco = "$env:ProgramData\Fastmedia\fastmedia.ico"
  if (-not (Test-Path -LiteralPath $fmIco)) { New-Item -ItemType Directory -Force -Path (Split-Path -Parent $fmIco) | Out-Null; try { Invoke-WebRequest -UseBasicParsing -Uri 'http://127.0.0.1:8800/static/fastmedia.ico' -OutFile $fmIco -TimeoutSec 20 } catch {} }
  $fmSh = New-Object -ComObject WScript.Shell
  $fmMenu = Join-Path $env:ProgramData "Microsoft\Windows\Start Menu\Programs"
  foreach ($fmDir in @($fmMenu, (Join-Path $env:PUBLIC "Desktop"))) {
    if (-not (Test-Path -LiteralPath $fmDir)) { continue }
    if ("$app" -eq "FastmediaAssistenza") {
      # lavoro 59: il programma col marchio ha gia' i suoi collegamenti col logo; via quello che puntava a RustDesk
      Remove-Item -LiteralPath (Join-Path $fmDir "Fastmedia Assistenza.lnk") -Force -ErrorAction SilentlyContinue
      continue
    }
    $fmL = $fmSh.CreateShortcut((Join-Path $fmDir "Fastmedia Assistenza.lnk"))
    $fmL.TargetPath = $exe; $fmL.WorkingDirectory = (Split-Path -Parent $exe)
    $fmL.Description = "Assistenza remota Fastmedia (RustDesk)"
    if (Test-Path -LiteralPath $fmIco) { $fmL.IconLocation = "$fmIco,0" }
    $fmL.Save()
  }
  # il collegamento «RustDesk» sul desktop di tutti: al suo posto c'e' quello Fastmedia (nel menu Start resta)
  Remove-Item -LiteralPath (Join-Path $env:PUBLIC "Desktop\RustDesk.lnk") -Force -ErrorAction SilentlyContinue
  if ($true) {
    $fmT = "[InternetShortcut]`r`nURL=https://hub.fastmedia.it/`r`n"
    if (Test-Path -LiteralPath $fmIco) { $fmT += "IconFile=$fmIco`r`nIconIndex=0`r`n" }
    [IO.File]::WriteAllText((Join-Path $fmMenu "Fastmedia Hub.url"), $fmT)
  }
} catch { Write-Host "collegamenti Fastmedia non creati: $($_.Exception.Message)" }
# a fine installazione apre la finestra di RustDesk (Simone, 09/12/2026). Tramite explorer.exe parte come l'utente
# davanti al PC, non come amministratore; mai da SYSTEM o senza finestra (GPO, attivita' pianificata)
try {
  if ([Environment]::UserInteractive -and -not [Security.Principal.WindowsIdentity]::GetCurrent().IsSystem -and (Test-Path $exe)) {
    Start-Process -FilePath "$env:windir\explorer.exe" -ArgumentList ('"' + $exe + '"')
  }
} catch {}
