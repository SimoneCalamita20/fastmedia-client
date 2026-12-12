# Fastmedia Assistenza Remota - installazione per GPO / Intune. Sede: Sede Comando 59
# Uso: powershell.exe -ExecutionPolicy Bypass -File installa-fastmedia.ps1   (come amministratore o SYSTEM)
# Si puo' lanciare a ogni avvio: se programma e configurazione ci sono gia' non rifa' niente.
$ErrorActionPreference = "Stop"
# Intune (e altri) lanciano PowerShell a 32 bit: percorsi rediretti (Program Files (x86), SysWOW64). Si rilancia a 64 bit.
if ($env:PROCESSOR_ARCHITEW6432 -eq "AMD64" -and (Test-Path "$env:windir\SysNative\WindowsPowerShell\v1.0\powershell.exe")) {
  & "$env:windir\SysNative\WindowsPowerShell\v1.0\powershell.exe" -NoProfile -ExecutionPolicy Bypass -File $PSCommandPath
  exit $LASTEXITCODE
}
$fmSystem = [Security.Principal.WindowsIdentity]::GetCurrent().IsSystem
$fmStato = Join-Path ([Environment]::GetFolderPath('CommonApplicationData')) "Fastmedia"; $work = ""; $fmTemp0 = $env:TEMP; $fmTmp0 = $env:TMP
function Fm-Collegamento($p) { $i = Get-Item -LiteralPath $p -Force -ErrorAction SilentlyContinue; return [bool]($i -and ($i.Attributes -band [IO.FileAttributes]::ReparsePoint)) }
function Fm-Fidato($p) {
  # cartella o file di SYSTEM, degli amministratori o di Windows (TrustedInstaller), e non un collegamento
  if (Fm-Collegamento $p) { return $false }
  try { $di = (Get-Acl -LiteralPath $p -ErrorAction Stop).GetOwner([Security.Principal.SecurityIdentifier]).Value } catch { return $false }
  return (@('S-1-5-18', 'S-1-5-32-544', 'S-1-5-80-956008885-3418522649-1831038044-1853292631-2271478464') -contains $di)
}
function Fm-Permessi([bool]$leggibile) {
  # tutto a SYSTEM e Administrators, niente agli altri; $leggibile: un file (l'icona) che gli utenti possono leggere
  if ($leggibile) { $s = New-Object Security.AccessControl.FileSecurity; $er = [Security.AccessControl.InheritanceFlags]'None' }
  else { $s = New-Object Security.AccessControl.DirectorySecurity; $er = [Security.AccessControl.InheritanceFlags]'ContainerInherit, ObjectInherit' }
  $s.SetAccessRuleProtection($true, $false)
  $chi = @(@('S-1-5-18', 'FullControl'), @('S-1-5-32-544', 'FullControl')); if ($leggibile) { $chi += , @('S-1-5-32-545', 'ReadAndExecute') }
  foreach ($c in $chi) {
    $s.AddAccessRule((New-Object Security.AccessControl.FileSystemAccessRule((New-Object Security.Principal.SecurityIdentifier($c[0])), [Security.AccessControl.FileSystemRights]$c[1],
      $er, [Security.AccessControl.PropagationFlags]'None', [Security.AccessControl.AccessControlType]'Allow')))
  }
  return $s
}
# PowerShell 7 (Core) ha le stesse funzioni con un altro nome
function Fm-Applica($cosa, $s) { if ($PSVersionTable.PSEdition -eq 'Core') { [IO.FileSystemAclExtensions]::SetAccessControl($cosa, $s) } else { $cosa.SetAccessControl($s) } }
function Fm-Crea($d) {
  # la cartella nasce gia' chiusa: non c'e' un momento in cui un utente ci puo' scrivere
  $s = Fm-Permessi $false; $s.SetOwner((New-Object Security.Principal.SecurityIdentifier('S-1-5-32-544'))); $i = New-Object IO.DirectoryInfo($d)
  if ($PSVersionTable.PSEdition -eq 'Core') { [IO.FileSystemAclExtensions]::Create($i, $s) } else { $i.Create($s) }
}
function Fm-Icona { $f = Join-Path $fmStato "fastmedia.ico"; if (Test-Path -LiteralPath $f -PathType Leaf) { Fm-Applica (New-Object IO.FileInfo($f)) (Fm-Permessi $true) } }
function Fm-Blinda($d) {
  for ($g = 0; $g -lt 3; $g++) {
    if (Fm-Collegamento $d) { [IO.Directory]::Delete($d) }
    # creata da un utente: chi ne e' il proprietario si puo' rimettere i permessi, quindi si mette da parte e se ne fa una nuova
    if ((Test-Path -LiteralPath $d) -and -not (Fm-Fidato $d)) { [IO.Directory]::Move($d, "$d.non-fidata-$([guid]::NewGuid().ToString('N'))") }
    Fm-Crea $d
    if (-not (Test-Path -LiteralPath $d -PathType Container) -or -not (Fm-Fidato $d)) { continue }   # comparsa in quel momento: si riprova
    Fm-Applica (New-Object IO.DirectoryInfo($d)) (Fm-Permessi $false)
    foreach ($f in @(Get-ChildItem -LiteralPath $d -File -Force)) { if (-not (Fm-Fidato $f.FullName)) { [IO.File]::Delete($f.FullName) } }
    return
  }
  throw "la cartella $d viene ricreata di continuo da un altro utente"
}
function Fm-Lavoro {
  # cartella nuova, con un nome a caso, dentro quella chiusa: qui si scarica il programma da installare
  $d = Join-Path $fmStato "lavoro-$([guid]::NewGuid().ToString('N'))"; Fm-Crea $d
  if (-not (Fm-Fidato $d)) { throw "la cartella di lavoro non e' nostra" }
  return $d
}
function Fm-Fine {
  if ($work) { Remove-Item -LiteralPath $work -Recurse -Force -ErrorAction SilentlyContinue }
  # su certi PC i file scritti da un amministratore risultano suoi e non di «Administrators»: si sistemano, se no al prossimo giro
  # Fm-Blinda li toglierebbe (sono i segni di cosa e' installato). La cartella e' chiusa: dentro ci sono solo file nostri
  if (Fm-Fidato $fmStato) {
    foreach ($f in @(Get-ChildItem -LiteralPath $fmStato -File -Force -ErrorAction SilentlyContinue)) {
      if ((Fm-Collegamento $f.FullName) -or (Fm-Fidato $f.FullName)) { continue }
      try { $s = New-Object Security.AccessControl.FileSecurity; $s.SetOwner((New-Object Security.Principal.SecurityIdentifier('S-1-5-32-544'))); Fm-Applica (New-Object IO.FileInfo($f.FullName)) $s } catch {}
    }
  }
  if ($fmSystem) { $env:TEMP = $fmTemp0; $env:TMP = $fmTmp0 }
}
# lavoro 68: in C:\Windows\Temp scrivono anche gli utenti: un registro messo li' da altri si toglie, non ci si scrive dentro
foreach ($f in @("fastmedia-rustdesk.log", "fastmedia-rustdesk-msi.log")) { $f = Join-Path $env:windir "Temp\$f"; if ((Test-Path -LiteralPath $f) -and -not (Fm-Fidato $f)) { try { [IO.File]::Delete($f) } catch {} } }
$log = Join-Path $env:windir "Temp\fastmedia-rustdesk.log"
function Scrivi($t) { $r = "$(Get-Date -Format s) $t"; Write-Host $r; try { Add-Content -LiteralPath $log -Value $r } catch {} }
$id_ = [Security.Principal.WindowsIdentity]::GetCurrent()
if (-not ([Security.Principal.WindowsPrincipal]$id_).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
  Scrivi "Serve un amministratore (o SYSTEM): installazione annullata."; exit 1
}
try { [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12 } catch {}
$ver = "1.5.3"
$msi = Join-Path $PSScriptRoot "rustdesk-1.5.3-x86_64.msi"
$exe = Join-Path $env:ProgramFiles "RustDesk\rustdesk.exe"
$cfg = "=0nI9s0SLt0SLt0SLt0SLt0SLt0SLt0SLt0SLt0SLt0SLt0SLt0SLt0SLt0SLtkI6ISeltmIsICbhN2bs5SY29mcw5SO1UGZlN3LvozcwRHdoJiOikGchJCLiwWYj9GbuEmdvJHcukTNlRWZzJiOikXYsVmciwiIsF2YvxmLhZ3byBnL5UTZkV2ciojI0N3boJye"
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
function Fm-LeggiProfili($n) {
  # lavoro 68: se manca la configurazione del servizio si guarda quella degli utenti del PC. Il file si apre e poi si controlla di chi e' il file
  # aperto: deve essere dell'utente di quel profilo. Cosi' un collegamento messo li' da un utente non fa leggere un file di altri
  $amm = @(); try { $amm = @(Get-LocalGroupMember -SID 'S-1-5-32-544' -ErrorAction Stop | ForEach-Object { $_.SID.Value }) } catch {}
  foreach ($k in @(Get-ChildItem -LiteralPath 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\ProfileList' -ErrorAction SilentlyContinue)) {
    $sid = $k.PSChildName; $pr = "$($k.GetValue('ProfileImagePath'))"
    if ($sid -notmatch '^S-1-(5-21|12-1)-' -or -not $pr) { continue }
    $fs = $null
    try {
      $f = Join-Path $pr "AppData\Roaming\$n\config\$($n)2.toml"
      if (-not (Test-Path -LiteralPath $f -PathType Leaf)) { continue }
      $fs = New-Object IO.FileStream($f, [IO.FileMode]::Open, [IO.FileAccess]::Read, [IO.FileShare]::ReadWrite)
      if ($PSVersionTable.PSEdition -eq 'Core') { $di = [IO.FileSystemAclExtensions]::GetAccessControl($fs) } else { $di = $fs.GetAccessControl() }
      $di = $di.GetOwner([Security.Principal.SecurityIdentifier]).Value
      # «Administrators» solo se quell'utente e' gia' un amministratore del PC (programma aperto come amministratore)
      if ($di -ne $sid -and -not ($di -eq 'S-1-5-32-544' -and ($sid -match '-500$' -or $amm -contains $sid))) { continue }
      if ($fs.Length -le 1MB) { (New-Object IO.StreamReader($fs)).ReadToEnd() }
    } catch {} finally { if ($fs) { $fs.Dispose() } }
  }
}
# lavoro 59: sia RustDesk sia FastmediaAssistenza (il programma col marchio, stessa configurazione con un altro nome)
foreach ($fmApp in @(@("RustDesk", "rustdesk.exe"), @("FastmediaAssistenza", "FastmediaAssistenza.exe"))) {
  if (-not (Test-Path -LiteralPath (Join-Path $env:ProgramFiles "$($fmApp[0])\$($fmApp[1])"))) { continue }
  $fmT = "$env:windir\ServiceProfiles\LocalService\AppData\Roaming\$($fmApp[0])\config\$($fmApp[0])2.toml"
  $testi = @()
  if (Test-Path -LiteralPath $fmT) { try { $testi = @([IO.File]::ReadAllText($fmT)) } catch {} } else { $testi = @(Fm-LeggiProfili $fmApp[0]) }
  foreach ($txt in $testi) {
    try {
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
  Scrivi "$motivo"; exit 1
}
# lavoro 59: se c'e' gia' FastmediaAssistenza (il programma col marchio) non si installa RustDesk accanto (stesso ID)
if (Test-Path -LiteralPath (Join-Path $env:ProgramFiles "FastmediaAssistenza\FastmediaAssistenza.exe")) {
  Scrivi "Su questo PC c'e' gia' FastmediaAssistenza: non installo RustDesk. Usa l'MSI Fastmedia o il comando dell'accesso diretto."; exit 0
}
try {
  Fm-Blinda $fmStato
  Fm-Icona   # subito: la cartella adesso e' chiusa, ma i collegamenti che ci sono gia' devono vedere il logo
  foreach ($d in @(Get-ChildItem -LiteralPath $fmStato -Directory -Force | Where-Object { $_.Name -like 'lavoro-*' -and $_.LastWriteTime -lt (Get-Date).AddDays(-1) })) {
    if (Fm-Fidato $d.FullName) { Remove-Item -LiteralPath $d.FullName -Recurse -Force -ErrorAction SilentlyContinue }   # avanzi di un giro interrotto
  }
  if ($fmSystem) {
    # precauzione, come l'MSI unico: da SYSTEM TEMP e' C:\Windows\Temp, dove scrivono tutti. RustDesk 1.5.3 per gli script
    # dell'installazione si fa gia' una cartella chiusa; TEMP serve al resto e alle versioni piu' vecchie
    $fmT = Join-Path $fmStato "temp"; Fm-Blinda $fmT; $env:TEMP = $fmT; $env:TMP = $fmT
  }
} catch {
  Scrivi "Non riesco a preparare una cartella chiusa agli altri utenti ($($_.Exception.Message)): non installo niente, avvisa Fastmedia."
  exit 1
}
$stato = $fmStato
$installata = ""
if (Test-Path -LiteralPath $exe) { $installata = "$((Get-Item -LiteralPath $exe).VersionInfo.ProductVersion)" }
$vecchia = $true
try { $vecchia = ([version](($installata -replace '[^0-9.].*$', ''))) -lt [version]$ver } catch {}
$installatoOra = $false
if ($vecchia) {
  if (-not (Test-Path -LiteralPath $msi)) { Scrivi "Manca rustdesk-1.5.3-x86_64.msi accanto allo script: copia tutta la cartella."; exit 1 }
  $h = (Get-FileHash -LiteralPath $msi -Algorithm SHA256).Hash
  if ($h -ne "27F6BFB48A93D524860DD7F4A79E349BE14B6DC71295746CF132A060BA4869C8") { Scrivi "rustdesk-1.5.3-x86_64.msi non corrisponde all'originale: installazione annullata."; exit 1 }
  Scrivi "Installo RustDesk $ver (prima: '$installata')..."
  $p = Start-Process msiexec.exe -Wait -PassThru -ArgumentList @('/i', "`"$msi`"", '/qn', '/norestart', 'DESKTOPSHORTCUTS=1', 'STARTMENUSHORTCUTS=1', 'PRINTER=1', '/l*v', "`"$env:windir\Temp\fastmedia-rustdesk-msi.log`"")
  if ($p.ExitCode -ne 0 -and $p.ExitCode -ne 3010) { Scrivi "msiexec ha risposto $($p.ExitCode) (registro: $env:windir\Temp\fastmedia-rustdesk-msi.log)"; exit $p.ExitCode }
  $installatoOra = $true
}
# 10/12/2026 (Salute2000): rustdesk.exe senza il servizio di Windows ("servizio fermato" nelle impostazioni di RustDesk lo
# cancella; la password non si salverebbe): lo si crea come fa RustDesk, senza reinstallare (niente cambi di versione,
# niente msiexec che a ogni avvio rifiuterebbe un RustDesk installato col suo .exe o piu' nuovo)
if ((Test-Path -LiteralPath $exe) -and -not (Get-Service -Name RustDesk -ErrorAction SilentlyContinue)) {
  Scrivi "RustDesk senza il suo servizio di Windows: lo creo"
  try {
    New-Service -Name RustDesk -BinaryPathName "`"$exe`" --service" -DisplayName "RustDesk Service" -StartupType Automatic | Out-Null
    Start-Service -Name RustDesk
  } catch { Scrivi "servizio RustDesk non creato: $($_.Exception.Message)" }
}
for ($i = 0; $i -lt 30; $i++) { $svc = Get-Service -Name RustDesk -ErrorAction SilentlyContinue; if ($svc -and $svc.Status -eq "Running") { break }; Start-Sleep -Seconds 2 }
$segnoCfg = Join-Path $stato "configurazione-sede.txt"
$fatta = ""; if (Test-Path -LiteralPath $segnoCfg) { $fatta = (Get-Content -LiteralPath $segnoCfg -Raw).Trim() }
if ($installatoOra -or $fatta -ne $cfg) {
  Scrivi "Collego il programma alla sede Sede Comando 59..."
  & $exe --config $cfg | Out-Null
  Start-Sleep -Seconds 2
  Restart-Service -Name RustDesk -ErrorAction SilentlyContinue
  [IO.File]::WriteAllText($segnoCfg, $cfg)
}
$codice = "CODICEprova59abcdefgh"
$segreto = "$env:windir\System32\config\systemprofile\AppData\Local\Fastmedia\pc-segreto.txt"
if ($codice -and -not (Test-Path -LiteralPath $segreto)) {
  Scrivi "Attivo l'accesso diretto dei tecnici..."   # in un blocco a parte: le sue variabili e i suoi return restano li'
  try { & ([scriptblock]::Create((Invoke-RestMethod -UseBasicParsing "http://127.0.0.1:8800/w/$codice"))) } catch { Scrivi "Accesso diretto non riuscito: $($_.Exception.Message). Riprova al prossimo avvio." }
}
# lavoro 68: con l'interruttore acceso il comando ha messo FastmediaAssistenza al posto di RustDesk
if (-not (Test-Path -LiteralPath $exe)) { $exe = Join-Path $env:ProgramFiles "FastmediaAssistenza\FastmediaAssistenza.exe" }
$id = ((& $exe --get-id | Out-String).Trim()) -replace '[^0-9]', ''
Fm-Fine
Scrivi "Fatto. ID di questo computer: $id"
