# Fastmedia Assistenza Remota - installazione dall'MSI. Sede: Sede Comando 59
# La lancia l'MSI come SYSTEM. Registro: C:\Windows\Temp\fastmedia-rustdesk.log
$ErrorActionPreference = "Stop"
$fmDentroMsi = $true   # lavoro 68: il comando lanciato da qui non deve avviare una seconda installazione di Windows
$fmSystem = [Security.Principal.WindowsIdentity]::GetCurrent().IsSystem
$fmStato = Join-Path ([Environment]::GetFolderPath('CommonApplicationData')) "Fastmedia"; $work = ""; $fmTemp0 = $env:TEMP; $fmTmp0 = $env:TMP
function Fm-Collegamento($p) {
  # collegamento simbolico o junction; per un file anche un collegamento fisico (lavoro 72): un altro nome di un file che sta altrove, anche di
  # sistema. Su un Windows vecchio e non aggiornato un utente lo puo' creare anche verso un file che non puo' modificare, e cambiarne i permessi
  # o scriverci cambierebbe quel file. Nel dubbio (file che non si apre, controllo che non risponde) vale come collegamento
  $i = Get-Item -LiteralPath $p -Force -ErrorAction SilentlyContinue
  if (-not $i) { return $false }
  if ($i.Attributes -band [IO.FileAttributes]::ReparsePoint) { return $true }
  if ($i.PSIsContainer) { return $false }   # una cartella non puo' avere collegamenti fisici
  try { $fs = [IO.File]::Open($i.FullName, 'Open', 'Read', 'ReadWrite'); $fs.Dispose() } catch { return $true }   # i nostri file si aprono sempre
  try { if ("$($i.LinkType)" -eq 'HardLink') { return $true } } catch { return $true }   # PowerShell 5 e 7: piu' di un nome
  # seconda verifica, anche dove PowerShell non lo dice (versioni vecchie): fsutil elenca i nomi del file, uno per riga
  try { $n = @(& "$env:windir\System32\fsutil.exe" hardlink list $i.FullName 2>$null | Where-Object { "$_".Trim() }); if ($LASTEXITCODE -eq 0 -and $n.Count -ne 1) { return $true } } catch {}
  return $false
}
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
function Fm-Icona {
  # lavoro 72: se e' un collegamento (anche fisico) non si toccano i permessi: si toglie il nome e l'icona si riscarica (comando) o resta senza
  $f = Join-Path $fmStato "fastmedia.ico"
  if (-not (Test-Path -LiteralPath $f -PathType Leaf)) { return }
  if (Fm-Collegamento $f) { try { [IO.File]::Delete($f) } catch {}; return }
  Fm-Applica (New-Object IO.FileInfo($f)) (Fm-Permessi $true)
}
function Fm-TogliCollegamenti($d) {
  # lavoro 72: in una cartella rimasta dalle versioni di prima (aperta agli utenti) si tolgono i collegamenti PRIMA di cambiarne i permessi, che
  # passerebbero anche ai file collegati. Si toglie solo il nome nella nostra cartella (il file collegato non cambia); solo il primo livello: nelle
  # sottocartelle non si entra (un utente potrebbe scambiarle con un collegamento proprio mentre ci si entra). $false se uno non si toglie
  foreach ($x in @(Get-ChildItem -LiteralPath $d -Force -ErrorAction SilentlyContinue)) {
    if (-not (Fm-Collegamento $x.FullName)) { continue }
    try { if ($x.PSIsContainer) { [IO.Directory]::Delete($x.FullName) } else { [IO.File]::Delete($x.FullName) } } catch { return $false }
  }
  return $true
}
function Fm-Blinda($d) {
  for ($g = 0; $g -lt 3; $g++) {
    if (Fm-Collegamento $d) { [IO.Directory]::Delete($d) }
    # lavoro 72: collegamenti che non si tolgono: la cartella si mette da parte (i segni dentro si perdono: al peggio si reinstalla)
    if ((Test-Path -LiteralPath $d) -and (Fm-Fidato $d) -and -not (Fm-TogliCollegamenti $d)) { [IO.Directory]::Move($d, "$d.non-fidata-$([guid]::NewGuid().ToString('N'))") }
    # creata da un utente: chi ne e' il proprietario si puo' rimettere i permessi, quindi si mette da parte e se ne fa una nuova
    if ((Test-Path -LiteralPath $d) -and -not (Fm-Fidato $d)) { [IO.Directory]::Move($d, "$d.non-fidata-$([guid]::NewGuid().ToString('N'))") }
    Fm-Crea $d
    if (-not (Test-Path -LiteralPath $d -PathType Container) -or -not (Fm-Fidato $d)) { continue }   # comparsa in quel momento: si riprova
    Fm-Applica (New-Object IO.DirectoryInfo($d)) (Fm-Permessi $false)
    # file non nostri e collegamenti (anche fisici, lavoro 72): via il nome; se non si riesce ci si ferma (catch di CARTELLE_PS)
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
$log = Join-Path $env:windir "Temp\fastmedia-rustdesk.log"
if ((Test-Path -LiteralPath $log) -and -not (Fm-Fidato $log)) { try { [IO.File]::Delete($log) } catch {} }
function Scrivi($t) { $r = "$(Get-Date -Format s) [msi] $t"; try { Add-Content -LiteralPath $log -Value $r } catch {} }
# lavoro 81: i programmi lanciati da qui non lavorano nella cartella dell'MSI (il «--tray» la terrebbe in uso e aggiornando
# Windows Installer non la potrebbe togliere)
try { Set-Location -LiteralPath (Join-Path $env:windir "System32"); [Environment]::CurrentDirectory = (Join-Path $env:windir "System32") } catch {}
try { [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12 } catch {}
$ver = "1.5.5"
$setup = Join-Path $PSScriptRoot "FastmediaAssistenza.exe"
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
$giaNostro = $false; $fmDubbio = $false
function Fm-LeggiProfili($n) {
  # lavoro 68: se manca la configurazione del servizio si guarda quella degli utenti del PC. Il file si apre e poi si controlla di chi e' il file
  # aperto: deve essere dell'utente di quel profilo. Cosi' un collegamento messo li' da un utente non fa leggere un file di altri
  # lavoro 72: nel dubbio non si salta. Un file di cui non si e' sicuri (di «Administrators» ma l'utente non risulta amministratore, per esempio
  # perche' lo e' tramite un gruppo del dominio; di un altro proprietario; o che non si riesce a leggere) esce col segno «#FM-DUBBIO»: se indica
  # un altro server ci si ferma, ma non vale come «gia' nostro» e la sua chiave non si manda alla console
  $amm = @(); try { $amm = @(Get-LocalGroupMember -SID 'S-1-5-32-544' -ErrorAction Stop | ForEach-Object { $_.SID.Value }) } catch {}
  foreach ($k in @(Get-ChildItem -LiteralPath 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\ProfileList' -ErrorAction SilentlyContinue)) {
    $sid = $k.PSChildName; $pr = "$($k.GetValue('ProfileImagePath'))"
    if ($sid -notmatch '^S-1-(5-21|12-1)-' -or -not $pr) { continue }
    # un profilo su un disco che non c'e' (Join-Path da' errore) non ha file: si passa oltre come prima
    $f = ""; try { $f = Join-Path $pr "AppData\Roaming\$n\config\$($n)2.toml"; if (-not (Test-Path -LiteralPath $f -PathType Leaf)) { $f = "" } } catch { $f = "" }
    if (-not $f) { continue }
    $fs = $null
    try {
      $fs = New-Object IO.FileStream($f, [IO.FileMode]::Open, [IO.FileAccess]::Read, [IO.FileShare]::ReadWrite)
      if ($PSVersionTable.PSEdition -eq 'Core') { $di = [IO.FileSystemAclExtensions]::GetAccessControl($fs) } else { $di = $fs.GetAccessControl() }
      $di = $di.GetOwner([Security.Principal.SecurityIdentifier]).Value
      # «Administrators» solo se quell'utente e' gia' un amministratore del PC (programma aperto come amministratore)
      $certo = ($di -eq $sid -or ($di -eq 'S-1-5-32-544' -and ($sid -match '-500$' -or $amm -contains $sid)))
      if ($fs.Length -gt 1MB) { throw "file troppo grande" }
      $t = (New-Object IO.StreamReader($fs)).ReadToEnd()
      if ($certo) { $t } else { "#FM-DUBBIO`n$t" }
    } catch { "#FM-DUBBIO-ERRORE" } finally { if ($fs) { $fs.Dispose() } }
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
      # lavoro 72: file di un profilo di cui non si e' sicuri (vedi Fm-LeggiProfili)
      if ("$txt" -eq '#FM-DUBBIO-ERRORE') { $fmDubbio = $true; continue }
      $dubbio = "$txt".StartsWith('#FM-DUBBIO')
      $mk = [regex]::Match($txt, '(?m)^\s*key\s*=\s*[''"]([^''"]*)[''"]')
      $mh = [regex]::Match($txt, '(?m)^\s*custom-rendezvous-server\s*=\s*[''"]([^''"]*)[''"]')
      $hPc = ($mh.Groups[1].Value -replace ':\d+$', '')
      if ($mk.Success -and $mk.Groups[1].Value -and -not ($chiaviOk -ccontains $mk.Groups[1].Value) -and -not ($chiaviTolte -ccontains $mk.Groups[1].Value) -and -not ($hostSede -and $hPc -ieq $hostSede)) {
        if ($dubbio) { $fmDubbio = $true; continue }
        $altro = $mh.Groups[1].Value; if (-not $altro) { $altro = "un server con un'altra chiave" }
        $altroKey = $mk.Groups[1].Value; $altroHost = $hPc
      } elseif (-not $dubbio -and $mk.Success -and $mk.Groups[1].Value -and -not ($chiaviTolte -ccontains $mk.Groups[1].Value)) { $giaNostro = $true }
    } catch { $fmDubbio = $true }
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
      Invoke-RestMethod -UseBasicParsing -Uri 'http://localhost:8800/api/pc/server-sconosciuto' -Method Post -ContentType 'application/json' -Body $corpo -TimeoutSec 15 | Out-Null
    } catch {}
  }
} elseif ($fmDubbio) {
  # lavoro 72 (Decisione 55): nel dubbio il PC non si sposta. Niente segnalazione alla console: la chiave letta non e' sicura
  $motivo = "In un profilo utente di questo PC c'e' una configurazione di RustDesk che potrebbe indicare un altro server, ma non riesco a capire se e' davvero di quell'utente: nel dubbio non sposto il PC. Avvisa Fastmedia: si controlla a mano."
} elseif ($controllaConsole -and -not $giaNostro) {
  # Decisione 56: prima di installare, la console dice se il PC (per nome) e' di un cliente con un server dedicato
  # 11/12/2026: tre tentativi (all'avvio del PC, con GPO o Intune, la rete puo' non essere ancora pronta)
  $corpo = @{ code = 'CODICEprova59abcdefgh'; hostname = $env:COMPUTERNAME } | ConvertTo-Json -Compress
  for ($t = 1; $t -le 3; $t++) {
    try {
      $rc = Invoke-RestMethod -UseBasicParsing -Uri 'http://localhost:8800/api/pc/controlla' -Method Post -ContentType 'application/json' -Body $corpo -TimeoutSec 30
      $motivo = ""; if ($rc.ferma) { $motivo = "$($rc.ferma)" }
      break
    } catch {
      $motivo = "Non riesco a controllare questo PC con la console ($($_.Exception.Message)): non installo niente, riprova tra poco."
      if ($t -lt 3) { Start-Sleep -Seconds 20 }
    }
  }
}
if ($motivo) {
  Scrivi "$motivo"; exit 1603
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
  exit 1603
}
$stato = $fmStato
# lavoro 59: FastmediaAssistenza (interruttore in console, o gia' sul PC) oppure il RustDesk ufficiale come prima
$cerafm = (Test-Path -LiteralPath (Join-Path $env:ProgramFiles "FastmediaAssistenza\FastmediaAssistenza.exe")) -or (Test-Path -LiteralPath (Join-Path $env:ProgramFiles "RustDesk\rustdesk.exe"))
$installatoOra = $false
# programma da usare: FastmediaAssistenza se l'interruttore in console e' acceso o se c'e' gia' (mai il RustDesk
# ufficiale accanto: avrebbe lo stesso ID), altrimenti il RustDesk ufficiale come prima
$rdExe = Join-Path $env:ProgramFiles "RustDesk\rustdesk.exe"
$fmExe = Join-Path $env:ProgramFiles "FastmediaAssistenza\FastmediaAssistenza.exe"
$marchioRel = 'v1.5.5-fm4'; $marchioSha = '67FF3A2063A92C29FF4C67187BEBDB031EF671EF5B8AFE2AFB23A53AC3D3C0D6'   # vuoti: interruttore spento in console
$soloUfficiale = $false   # MSI dei tecnici: sempre il RustDesk ufficiale, FastmediaAssistenza non si tocca
$conMarchio = (-not $soloUfficiale) -and (($marchioRel -ne '') -or (Test-Path -LiteralPath $fmExe))
$togliUfficiale = $false; $migra = $false; $idVecchio = ""; $fmCreati = New-Object System.Collections.ArrayList
if ($conMarchio -and (Test-Path -LiteralPath $rdExe)) {
  # revisore del lavoro 59: l'ID di RustDesk si legge prima di toccare niente. RustDesk si toglie solo se alla fine
  # FastmediaAssistenza ha lo stesso ID; se l'ID non si legge, o FastmediaAssistenza c'e' gia' con un altro ID (es.
  # installato dalla pagina download), non si tocca niente e si resta su RustDesk come prima
  for ($i = 0; $i -lt 5 -and -not $idVecchio; $i++) { $idVecchio = ((& $rdExe --get-id | Out-String).Trim()) -replace '[^0-9]', ''; if (-not $idVecchio) { Start-Sleep -Seconds 2 } }
  $idFm = ""; if (Test-Path -LiteralPath $fmExe) { $idFm = ((& $fmExe --get-id | Out-String).Trim()) -replace '[^0-9]', '' }
  if (-not $idVecchio -or ((Test-Path -LiteralPath $fmExe) -and $idFm -ne $idVecchio)) {
    Scrivi "Resto su RustDesk: $(if (-not $idVecchio) { 'ID di RustDesk non leggibile' } else { "FastmediaAssistenza c'e' gia' con un altro ID ($idFm, RustDesk $idVecchio)" }). Avvisa Fastmedia."
    $conMarchio = $false; $idVecchio = ""
  } else {
    $togliUfficiale = $true   # alla fine si toglie il RustDesk ufficiale (dopo il controllo dell'ID)
    $migra = -not (Test-Path -LiteralPath $fmExe)
  }
}
if ($conMarchio) { $app = "FastmediaAssistenza"; $exe = $fmExe; $proc = "FastmediaAssistenza" } else { $app = "RustDesk"; $exe = $rdExe; $proc = "rustdesk" }
$svcName = $app
function Rimetti-Ufficiale {
  # qualcosa non e' andato: via FastmediaAssistenza appena messo (solo se messo adesso) e la sua configurazione copiata,
  # RustDesk come prima
  if ($migra) {
    if (Test-Path -LiteralPath $fmExe) { try { $q = Start-Process -FilePath $fmExe -ArgumentList "--uninstall" -PassThru; $null = $q.WaitForExit(120000) } catch {} }
    foreach ($d in @($fmCreati)) { Remove-Item -LiteralPath $d -Recurse -Force -ErrorAction SilentlyContinue }
    Remove-Item -LiteralPath (Join-Path $env:ProgramData "Fastmedia\programma-release.txt") -Force -ErrorAction SilentlyContinue
  }
  try { Set-Service -Name RustDesk -StartupType Automatic -ErrorAction Stop; Start-Service -Name RustDesk -ErrorAction SilentlyContinue } catch {}
}
if ($conMarchio) {
  $segnoRel = Join-Path $env:ProgramData "Fastmedia\programma-release.txt"
  # lavoro 72: un segno che e' un collegamento (anche fisico) non si legge: vale come se non ci fosse (si reinstalla)
  $relInst = ""; if ((Test-Path -LiteralPath $segnoRel) -and -not (Fm-Collegamento $segnoRel)) { $relInst = (Get-Content -LiteralPath $segnoRel -Raw).Trim() }
  if ($marchioRel -and (-not (Test-Path -LiteralPath $fmExe) -or $relInst -ne $marchioRel)) {
    Scrivi "Programma di assistenza FastmediaAssistenza $marchioRel"
    $setupFm = Join-Path $PSScriptRoot "FastmediaAssistenza.exe"
    if ((Get-FileHash -LiteralPath $setupFm -Algorithm SHA256).Hash -ne $marchioSha) {
      Remove-Item -LiteralPath $setupFm -Force -ErrorAction SilentlyContinue
      Scrivi "ERRORE: il programma scaricato non e' quello di Fastmedia (impronta diversa). Non installo niente, avvisa Fastmedia."
      exit 1603
    }
    # revisore: un errore qui dentro ($ErrorActionPreference = "Stop") non deve lasciare RustDesk fermo e disattivato
    try {
    if ($migra) {
      # passaggio da RustDesk: si ferma RustDesk e si copia la sua configurazione col nome nuovo (stesso ID e stessa chiave)
      Scrivi "Passo da RustDesk a FastmediaAssistenza tenendo lo stesso ID ($idVecchio)"
      Stop-Service -Name RustDesk -Force -ErrorAction SilentlyContinue
      try { Set-Service -Name RustDesk -StartupType Disabled -ErrorAction Stop } catch {}
      Get-Process -Name rustdesk -ErrorAction SilentlyContinue | Stop-Process -Force -ErrorAction SilentlyContinue
      Start-Sleep -Seconds 2
      $radici = @("$env:windir\ServiceProfiles\LocalService\AppData\Roaming", "$env:windir\System32\config\systemprofile\AppData\Roaming")
      # lavoro 66: solo le cartelle dei servizi (ID, chiave, server e password stanno li'). Nelle cartelle degli utenti, da
      # amministratore o SYSTEM, non si scrive e non si cancella niente: un utente potrebbe scambiare cartelle e collegamenti
      # durante la copia. Il programma nuovo prende l'ID dal servizio; le preferenze personali di RustDesk non passano
      foreach ($r in $radici) {
        $da = Join-Path $r "RustDesk\config"; $a = Join-Path $r "FastmediaAssistenza\config"
        if (-not (Test-Path -LiteralPath $da) -or (Test-Path -LiteralPath (Join-Path $a "FastmediaAssistenza.toml"))) { continue }
        # sicurezza: niente link/junction
        $sospetto = $false; $q = $da
        for ($i = 0; $i -lt 3; $i++) { $it = Get-Item -LiteralPath $q -Force -ErrorAction SilentlyContinue; if (-not $it -or ($it.Attributes -band [IO.FileAttributes]::ReparsePoint)) { $sospetto = $true; break }; $q = Split-Path -Parent $q }
        foreach ($q in @((Join-Path $r "FastmediaAssistenza"), $a)) { if ((Test-Path -LiteralPath $q) -and ((Get-Item -LiteralPath $q -Force).Attributes -band [IO.FileAttributes]::ReparsePoint)) { $sospetto = $true } }
        if ($sospetto) { Scrivi "Salto $da (collegamento inatteso)"; continue }
        if (-not (Test-Path -LiteralPath (Join-Path $r "FastmediaAssistenza"))) { [void]$fmCreati.Add((Join-Path $r "FastmediaAssistenza")) }
        New-Item -ItemType Directory -Force -Path $a | Out-Null
        Get-ChildItem -LiteralPath $da -File -Force -ErrorAction SilentlyContinue | Where-Object { $_.Name -like 'RustDesk*' -and -not ($_.Attributes -band [IO.FileAttributes]::ReparsePoint) } | ForEach-Object {
          Copy-Item -LiteralPath $_.FullName -Destination (Join-Path $a ($_.Name -replace '^RustDesk', 'FastmediaAssistenza')) -Force }
      }
    }
    Scrivi "Installo FastmediaAssistenza..."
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
      Scrivi "Installazione di FastmediaAssistenza non riuscita$(if ($migra) { ': RustDesk resta com''era' })."
      exit 1603
    }
    } catch {
      if ($migra) { Rimetti-Ufficiale }
      Scrivi "Installazione di FastmediaAssistenza non riuscita ($($_.Exception.Message))$(if ($migra) { ': RustDesk resta com''era' })."
      exit 1603
    }
    New-Item -ItemType Directory -Force -Path (Split-Path -Parent $segnoRel) | Out-Null
    # lavoro 72: il segno si riscrive sempre da zero (via il nome vecchio, poi un file nuovo): mai dentro un file collegato
    [IO.File]::Delete($segnoRel); [IO.File]::WriteAllText($segnoRel, $marchioRel)
  }
  if ($togliUfficiale -and -not $migra) {
    # FastmediaAssistenza c'e' gia' e c'e' anche RustDesk: RustDesk fermo subito (stesso ID), tolto alla fine
    Stop-Service -Name RustDesk -Force -ErrorAction SilentlyContinue
    try { Set-Service -Name RustDesk -StartupType Disabled -ErrorAction Stop } catch {}
    Get-Process -Name rustdesk -ErrorAction SilentlyContinue | Stop-Process -Force -ErrorAction SilentlyContinue
  }
}
if ($conMarchio) {
  $installatoOra = [bool]($marchioRel -and $relInst -ne $marchioRel)
  # alla disinstallazione si toglie FastmediaAssistenza solo se prima sul PC non c'era nessun programma di assistenza
  if ($installatoOra -and -not $cerafm -and (Test-Path -LiteralPath $exe)) { [IO.File]::WriteAllText((Join-Path $stato "fastmediaassistenza-da-msi.txt"), $marchioRel) }
}
if (-not $conMarchio) {
$cera = Test-Path -LiteralPath $exe   # RustDesk c'era gia' prima di questo MSI (anche con la versione del file vuota)
$installata = ""
if (Test-Path -LiteralPath $exe) { $installata = "$((Get-Item -LiteralPath $exe).VersionInfo.ProductVersion)" }
$vecchia = $true
try { $vecchia = ([version](($installata -replace '[^0-9.].*$', ''))) -lt [version]$ver } catch {}
$installatoOra = $false
if ($vecchia -and $marchioRel) {
  # revisore del lavoro 59: in questo MSI c'e' FastmediaAssistenza, non RustDesk (si e' restati su RustDesk perche' l'ID
  # non si poteva controllare): RustDesk non si aggiorna
  Scrivi "RustDesk resta la versione '$installata' (questo MSI contiene FastmediaAssistenza)"
} elseif ($vecchia) {
  if ((Get-FileHash -LiteralPath $setup -Algorithm SHA256).Hash -ne "67FF3A2063A92C29FF4C67187BEBDB031EF671EF5B8AFE2AFB23A53AC3D3C0D6") { Scrivi "programma non uguale all'originale: annullato"; exit 1603 }
  Scrivi "Installo RustDesk $ver (prima: '$installata')"
  $inst = Start-Process -FilePath $setup -ArgumentList "--silent-install" -PassThru
  for ($i = 0; $i -lt 90; $i++) {
    Start-Sleep -Seconds 2
    if (-not $inst.HasExited) { continue }
    $ancora = @(Get-CimInstance Win32_Process -Filter "Name LIKE 'rustdesk%'" -ErrorAction SilentlyContinue | Where-Object { "$($_.CommandLine)" -match '--silent-install' })
    if (-not $ancora.Count -and (Test-Path $exe) -and ((Get-Service -Name RustDesk -ErrorAction SilentlyContinue) -or $i -ge 10)) { break }
  }
  if (-not (Test-Path $exe)) { Scrivi "installazione di RustDesk non riuscita"; exit 1603 }
  $installatoOra = $true
  # il segno solo se RustDesk adesso e' davvero la versione nuova: sopra un RustDesk installato con l'MSI ufficiale
  # l'installazione rifiuta di partire, e alla disinstallazione non si deve togliere il programma del cliente (10/12/2026)
  $ora = "$((Get-Item -LiteralPath $exe).VersionInfo.ProductVersion)"
  $aggiornato = $false
  try { $aggiornato = ([version](($ora -replace '[^0-9.].*$', ''))) -ge [version]$ver } catch {}
  # Decisione 52: il segno solo se prima RustDesk non c'era (un RustDesk del cliente, anche aggiornato da noi, resta);
  # un segno gia' scritto da un'installazione precedente di questo MSI resta com'e'
  if ($aggiornato -and -not $cera) { [IO.File]::WriteAllText((Join-Path $stato "rustdesk-da-msi.txt"), $ver) }   # alla disinstallazione si toglie solo questo
  if (-not $aggiornato) { Scrivi "RustDesk non si e' aggiornato (forse installato con un pacchetto MSI): resta la versione $ora" }
}
}
# 10/12/2026 (Salute2000): rustdesk.exe senza il servizio di Windows ("servizio fermato" nelle impostazioni di RustDesk lo
# cancella; la password non si salverebbe): lo si crea come fa RustDesk, senza reinstallare (niente cambi di versione,
# niente msiexec che a ogni avvio rifiuterebbe un RustDesk installato col suo .exe o piu' nuovo)
if ((Test-Path -LiteralPath $exe) -and -not (Get-Service -Name $svcName -ErrorAction SilentlyContinue)) {
  Scrivi "$app senza il suo servizio di Windows: lo creo"
  try {
    New-Service -Name $svcName -BinaryPathName "`"$exe`" --service" -DisplayName "$app Service" -StartupType Automatic | Out-Null
    Start-Service -Name $svcName
  } catch { Scrivi "servizio $app non creato: $($_.Exception.Message)" }
}
for ($i = 0; $i -lt 30; $i++) { $svc = Get-Service -Name $svcName -ErrorAction SilentlyContinue; if ($svc -and $svc.Status -eq "Running") { break }; Start-Sleep -Seconds 2 }
if (-not (Get-Service -Name $svcName -ErrorAction SilentlyContinue)) { Scrivi "servizio $app assente anche dopo l'installazione: la password non si potra' salvare" }
$segnoCfg = Join-Path $stato "configurazione-sede.txt"
$fatta = ""; if (Test-Path -LiteralPath $segnoCfg) { $fatta = (Get-Content -LiteralPath $segnoCfg -Raw).Trim() }
if ($installatoOra -or $fatta -ne $cfg) {
  Scrivi "Collego il programma alla sede Sede Comando 59"
  & $exe --config $cfg | Out-Null
  Start-Sleep -Seconds 2
  Restart-Service -Name $svcName -ErrorAction SilentlyContinue
  [IO.File]::WriteAllText($segnoCfg, $cfg)
}
# lavoro 59: dopo il passaggio da RustDesk l'ID deve essere lo stesso; poi via il RustDesk ufficiale
$id = ""
for ($i = 0; $i -lt 15 -and -not $id; $i++) { $id = ((& $exe --get-id | Out-String).Trim()) -replace '[^0-9]', ''; if (-not $id) { Start-Sleep -Seconds 2 } }
# MSI 3.0.4 (voce msi-unico-id-presto): subito dopo il riavvio del servizio «--get-id» puo' dare per qualche secondo un ID diverso:
# nel passaggio da RustDesk si rilegge per un minuto al massimo prima di decidere di tornare indietro
if ($togliUfficiale -and $idVecchio -and $id -ne $idVecchio) {
  for ($i = 0; $i -lt 30 -and $id -ne $idVecchio; $i++) { Start-Sleep -Seconds 2; $id = ((& $exe --get-id | Out-String).Trim()) -replace '[^0-9]', '' }
  Scrivi "ID riletto: $id (RustDesk aveva $idVecchio)"
}
if ($togliUfficiale -and (-not $id -or (-not $nuovoId -and $id -ne $idVecchio))) {
  Scrivi "Dopo il passaggio a FastmediaAssistenza l'ID non e' piu' quello di prima ($idVecchio, ora $id): rimetto RustDesk com'era. Avvisa Fastmedia."
  Rimetti-Ufficiale
  exit 1603
}
if ($togliUfficiale -and (Test-Path -LiteralPath $rdExe)) {
  Scrivi "Tolgo il RustDesk di prima (FastmediaAssistenza ha preso il suo posto con lo stesso ID)"
  # lavoro 68: se RustDesk viene dal suo MSI (anche dal nostro ZIP per GPO e Intune), «--uninstall» apre una finestra di conferma:
  # da SYSTEM non la vede nessuno e RustDesk resta. Il comando lo toglie in silenzio; l'MSI non puo' (due installazioni insieme): resta fermo
  $msiRd = @(Get-ChildItem -LiteralPath 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall' -ErrorAction SilentlyContinue | Where-Object {
    $_.PSChildName -match '^\{[0-9A-Fa-f-]{36}\}$' -and $_.GetValue('WindowsInstaller') -eq 1 -and $_.GetValue('DisplayName') -eq 'RustDesk' } | ForEach-Object { $_.PSChildName })
  try {
    if ($msiRd.Count) {
      
    } else { $q = Start-Process -FilePath $rdExe -ArgumentList "--uninstall" -PassThru; $null = $q.WaitForExit(120000) }
  } catch {}
  for ($i = 0; $i -lt 30 -and -not ($msiRd.Count -and $true) -and (Get-Service -Name RustDesk -ErrorAction SilentlyContinue); $i++) { Start-Sleep -Seconds 2 }
  if (Get-Service -Name RustDesk -ErrorAction SilentlyContinue) { Scrivi "RustDesk non si e' disinstallato: resta fermo e disattivato" }
  Start-Service -Name $svcName -ErrorAction SilentlyContinue
}
$codice = "CODICEprova59abcdefgh"
if ($codice) {
  # accesso diretto (password per PC, rubrica) e, se acceso in console per questo cliente, il controllo giornaliero:
  # lo fa il comando della sede, in un blocco a parte (le sue variabili e i suoi return restano li'). Se la rete non c'e'
  # l'MSI resta installato: si rilancia l'MSI (riparazione) o il comando dalla console.
  Scrivi "Attivo l'accesso diretto dei tecnici"
  try { & ([scriptblock]::Create((Invoke-RestMethod -UseBasicParsing "http://localhost:8800/w/$codice"))) *>&1 | ForEach-Object { Scrivi "$_" } } catch { Scrivi "accesso diretto non riuscito: $($_.Exception.Message)" }
}
# Simone, 11 e 12/12/2026: un solo collegamento «Assistenza Fastmedia» sul desktop e uno nel menu Start, al posto di quelli dei
# programmi (cambia solo quello che si vede dove si clicca) e, per i clienti, «Fastmedia Hub».
try {
  $fmIco = "$PSScriptRoot\fastmedia.ico"
  
  $fmSh = New-Object -ComObject WScript.Shell
  $fmMenu = Join-Path $env:ProgramData "Microsoft\Windows\Start Menu\Programs"; $fmDesk = Join-Path $env:PUBLIC "Desktop"
  foreach ($fmDir in @($fmMenu, $fmDesk)) {
    if (-not (Test-Path -LiteralPath $fmDir)) { continue }
    $fmL = $fmSh.CreateShortcut((Join-Path $fmDir "Assistenza Fastmedia.lnk"))
    $fmL.TargetPath = $exe; $fmL.Arguments = ""; $fmL.WorkingDirectory = (Split-Path -Parent $exe)
    $fmL.Description = "Assistenza remota Fastmedia"
    # il programma col marchio ha gia' il logo dentro; per RustDesk si usa la nostra icona
    $fmL.IconLocation = "$exe,0"
    if ("$app" -ne "FastmediaAssistenza" -and (Test-Path -LiteralPath $fmIco)) { $fmL.IconLocation = "$fmIco,0" }
    $fmL.Save()
  }
  $fmNostri = @((Join-Path $env:ProgramFiles "RustDesk\rustdesk.exe"), (Join-Path $env:ProgramFiles "FastmediaAssistenza\FastmediaAssistenza.exe"))
  $fmNostro = { param($l) try { (Test-Path -LiteralPath $l -PathType Leaf) -and ($fmNostri -contains $fmSh.CreateShortcut($l).TargetPath) } catch { $false } }
  foreach ($fmN in @("Fastmedia Assistenza", "RustDesk Fastmedia", "FastmediaAssistenza", "RustDesk")) {
    foreach ($fmDir in @($fmMenu, $fmDesk)) { $fmV = Join-Path $fmDir "$fmN.lnk"; if (& $fmNostro $fmV) { Remove-Item -LiteralPath $fmV -Force -ErrorAction SilentlyContinue } }
    $fmC = Join-Path $fmMenu $fmN; $fmV = Join-Path $fmC "$fmN.lnk"
    if ((Test-Path -LiteralPath $fmC -PathType Container) -and (-not (Test-Path -LiteralPath $fmV) -or (& $fmNostro $fmV))) {
      Remove-Item -LiteralPath $fmV, (Join-Path $fmC "Uninstall $fmN.lnk") -Force -ErrorAction SilentlyContinue
      if (-not @(Get-ChildItem -LiteralPath $fmC -Force -ErrorAction SilentlyContinue).Count) { Remove-Item -LiteralPath $fmC -Force -ErrorAction SilentlyContinue }
    }
  }
  if ($true) {
    $fmT = "[InternetShortcut]`r`nURL=https://hub.fastmedia.it/`r`n"
    if (Test-Path -LiteralPath $fmIco) { $fmT += "IconFile=$fmIco`r`nIconIndex=0`r`n" }
    [IO.File]::WriteAllText((Join-Path $fmMenu "Fastmedia Hub.url"), $fmT)
  }
} catch { Scrivi "collegamenti Fastmedia non creati: $($_.Exception.Message)" }
# lavoro 81: la cartella dell'MSI fino ad allora («Fastmedia Assistenza») si toglie solo se e' vuota e non e' questa
$fmVecchia = Join-Path $env:ProgramFiles "Fastmedia Assistenza"
if ((Test-Path -LiteralPath $fmVecchia -PathType Container) -and $PSScriptRoot -ne $fmVecchia -and -not ((Get-Item -LiteralPath $fmVecchia -Force).Attributes -band [IO.FileAttributes]::ReparsePoint) -and -not @(Get-ChildItem -LiteralPath $fmVecchia -Force -ErrorAction SilentlyContinue).Count) {
  try { [IO.Directory]::Delete($fmVecchia, $false); Scrivi "tolta la cartella vecchia (vuota) $fmVecchia" } catch { Scrivi "cartella vecchia $fmVecchia non tolta: $($_.Exception.Message)" }
}
$id = ((& $exe --get-id | Out-String).Trim()) -replace '[^0-9]', ''
Scrivi "Fatto. ID di questo computer: $id"
exit 0
