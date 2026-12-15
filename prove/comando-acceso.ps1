# Fastmedia Assistenza Remota - installa il programma e attiva l'accesso diretto dei tecnici.
# Sede: Sede Comando 59. Lanciare in PowerShell come Amministratore.
$ErrorActionPreference = "Stop"
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
$ProgressPreference = "SilentlyContinue"   # in PowerShell 5.1 la barra di avanzamento rende il download lentissimo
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
# Modifica rapida della finestra spenta: con un clic nella finestra Windows la mette in pausa finche' non si preme Invio
if (-not $fmSystem) { try {   # da SYSTEM non c'e' nessuna finestra
  Add-Type -Namespace FM -Name Finestra -MemberDefinition '[DllImport("kernel32.dll")] public static extern IntPtr GetStdHandle(int h); [DllImport("kernel32.dll")] public static extern bool GetConsoleMode(IntPtr h, out uint m); [DllImport("kernel32.dll")] public static extern bool SetConsoleMode(IntPtr h, uint m);'
  $hIn = [FM.Finestra]::GetStdHandle(-10); $modo = [uint32]0
  if ([FM.Finestra]::GetConsoleMode($hIn, [ref]$modo)) {
    $modo = $modo -bor 0x80; if ($modo -band 0x40) { $modo = $modo - 0x40 }   # +ENABLE_EXTENDED_FLAGS, -ENABLE_QUICK_EDIT_MODE
    [void][FM.Finestra]::SetConsoleMode($hIn, [uint32]$modo)
  }
} catch {} }
$p = New-Object Security.Principal.WindowsPrincipal([Security.Principal.WindowsIdentity]::GetCurrent())
if (-not $p.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) { Write-Host "Apri PowerShell come Amministratore e rilancia il comando." -ForegroundColor Red; return }
# lavoro 84 (Decisione 96): se il comando si ferma, la console lo sa (nome del PC e motivo, niente password)
function Fm-Esito($m) { try { $j = @{ code = 'CODICEprova59abcdefgh'; hostname = $env:COMPUTERNAME; motivo = "$m"; da = 'comando' } | ConvertTo-Json -Compress; Invoke-RestMethod -UseBasicParsing -Method Post -Uri 'http://localhost:8800/api/pc/esito' -ContentType 'application/json; charset=utf-8' -Body ([Text.Encoding]::UTF8.GetBytes($j)) -TimeoutSec 15 | Out-Null } catch {} }
function Fm-Errore($m) { Write-Host "$m" -ForegroundColor Red; Fm-Esito $m }
if ([Environment]::OSVersion.Version -lt [version]'10.0') { Fm-Errore "Windows troppo vecchio per il programma di assistenza: serve Windows 10 o 11. Non installo niente."; return }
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
  Fm-Errore "$motivo"; return
}
try {   # lavoro 68: comunque finisca, alla fine Fm-Fine toglie la cartella di lavoro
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
  Fm-Errore "Non riesco a preparare una cartella chiusa agli altri utenti ($($_.Exception.Message)): non installo niente, avvisa Fastmedia."
  return
}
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
    Write-Host "Resto su RustDesk: $(if (-not $idVecchio) { 'ID di RustDesk non leggibile' } else { "FastmediaAssistenza c'e' gia' con un altro ID ($idFm, RustDesk $idVecchio)" }). Avvisa Fastmedia."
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
    Write-Host "Programma di assistenza FastmediaAssistenza $marchioRel"
    $work = Fm-Lavoro   # lavoro 68: cartella nuova, chiusa agli utenti normali
    $setupFm = Join-Path $work "FastmediaAssistenza-setup.exe"
    Write-Host "Scarico il programma di assistenza (FastmediaAssistenza $marchioRel)..."
    try { Invoke-WebRequest -Uri "https://github.com/SimoneCalamita20/fastmedia-client/releases/download/$marchioRel/FastmediaAssistenza.exe" -OutFile $setupFm -UseBasicParsing }
    catch { Fm-Errore "Download del programma non riuscito ($($_.Exception.Message)): non installo niente, riprova tra poco."; return }
    if ((Get-FileHash -LiteralPath $setupFm -Algorithm SHA256).Hash -ne $marchioSha) {
      Remove-Item -LiteralPath $setupFm -Force -ErrorAction SilentlyContinue
      Fm-Errore "ERRORE: il programma scaricato non e' quello di Fastmedia (impronta diversa). Non installo niente, avvisa Fastmedia."
      return
    }
    # revisore: un errore qui dentro ($ErrorActionPreference = "Stop") non deve lasciare RustDesk fermo e disattivato
    try {
    if ($migra) {
      # passaggio da RustDesk: si ferma RustDesk e si copia la sua configurazione col nome nuovo (stesso ID e stessa chiave)
      Write-Host "Passo da RustDesk a FastmediaAssistenza tenendo lo stesso ID ($idVecchio)"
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
      Fm-Errore "Installazione di FastmediaAssistenza non riuscita$(if ($migra) { ': RustDesk resta com''era' })."
      return
    }
    } catch {
      if ($migra) { Rimetti-Ufficiale }
      Fm-Errore "Installazione di FastmediaAssistenza non riuscita ($($_.Exception.Message))$(if ($migra) { ': RustDesk resta com''era' })."
      return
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
if (-not $conMarchio) {
# installa se manca o se e' piu' vecchio della versione scelta da Fastmedia (10/12/2026, come l'MSI); mai indietro
$daInstallare = -not (Test-Path $exe); $daAggiornare = $false
if (-not $daInstallare) {
  try { $daAggiornare = [version](("$((Get-Item -LiteralPath $exe).VersionInfo.ProductVersion)") -replace '[^0-9.].*$', '') -lt [version]'1.5.5' } catch {}
  if ($daAggiornare) { Write-Host "RustDesk installato e' piu' vecchio di 1.5.5: lo aggiorno."; $daInstallare = $true }
}
if ($daInstallare) {
  Write-Host "Scarico il programma di assistenza (RustDesk 1.5.5)..."
  $work = Fm-Lavoro   # lavoro 68: cartella nuova, chiusa agli utenti normali
  $setup = Join-Path $work "rustdesk-setup.exe"
  Invoke-WebRequest -Uri "https://github.com/rustdesk/rustdesk/releases/download/1.5.5/rustdesk-1.5.5-x86_64.exe" -OutFile $setup -UseBasicParsing
  $atteso = '24102101FEBD3CECD44A31B015C36221BB21BD5369A580435252B43353888CD9'   # impronta del file ufficiale, scritta nella console
  if ($atteso) {
    if ((Get-FileHash -LiteralPath $setup -Algorithm SHA256).Hash -ne $atteso) {
      Remove-Item -LiteralPath $setup -Force -ErrorAction SilentlyContinue
      Fm-Errore "ERRORE: il file scaricato non corrisponde all'originale di RustDesk. Installazione annullata, avvisa Fastmedia."; return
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
  if (-not (Test-Path $exe)) { Fm-Errore "Installazione non riuscita."; return }
  if ($daAggiornare) {
    # RustDesk non si installa sopra un suo pacchetto MSI ufficiale: resta la versione di prima (si va avanti lo stesso)
    $ancoraVecchio = $false
    try { $ancoraVecchio = [version](("$((Get-Item -LiteralPath $exe).VersionInfo.ProductVersion)") -replace '[^0-9.].*$', '') -lt [version]'1.5.5' } catch {}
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
  Fm-Errore "Il servizio di Windows di $app non c'e' e non riesco a crearlo: senza il servizio l'accesso diretto non funziona. Disinstalla $app da Impostazioni, App, e rilancia il comando, oppure avvisa Fastmedia."
  if ($togliUfficiale) { Rimetti-Ufficiale }   # lavoro 59: RustDesk non resta fermo e disattivato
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
  # lavoro 68: solo le cartelle dei servizi. Nelle cartelle degli utenti, da amministratore o SYSTEM, non si scrive: un utente potrebbe
  # scambiare cartelle e collegamenti. L'ID lo da' il servizio, e il programma aperto da un utente lo prende da li'
  $fatti = 0
  foreach ($f in $files) {
    if (-not (Test-Path -LiteralPath $f)) { continue }
    # sicurezza: niente link/junction
    $sospetto = $false; $p = $f
    for ($i = 0; $i -lt 5; $i++) {
      $it = Get-Item -LiteralPath $p -Force -ErrorAction SilentlyContinue
      if (-not $it -or ($it.Attributes -band [IO.FileAttributes]::ReparsePoint)) { $sospetto = $true; break }
      $p = Split-Path -Parent $p
    }
    if ($sospetto) { Write-Host "Salto $f (collegamento inatteso)" -ForegroundColor Yellow; continue }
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
  Fm-Errore "$app non ha salvato la password: non la comunico alla console (non funzionerebbe). Riprova il comando tra qualche minuto o avvisa Fastmedia. Risposta di ${app}: $pwOut"
  if ($togliUfficiale) { Rimetti-Ufficiale }   # lavoro 59: RustDesk come prima
  return
}
Restart-Service -Name $svcName -ErrorAction SilentlyContinue
$id = ""
for ($i = 0; $i -lt 15 -and -not $id; $i++) { Start-Sleep -Seconds 2; $id = ((& $exe --get-id | Out-String).Trim()) -replace '[^0-9]', '' }
$prima = ""; if ($nuovoId -and $old -and $old -ne $id) { $prima = $old }
if ($togliUfficiale -and (-not $id -or (-not $nuovoId -and $id -ne $idVecchio))) {
  Write-Host "Dopo il passaggio a FastmediaAssistenza l'ID non e' piu' quello di prima ($idVecchio, ora $id): rimetto RustDesk com'era. Avvisa Fastmedia."
  Rimetti-Ufficiale
  return
}
if ($togliUfficiale -and (Test-Path -LiteralPath $rdExe)) {
  Write-Host "Tolgo il RustDesk di prima (FastmediaAssistenza ha preso il suo posto con lo stesso ID)"
  # lavoro 68: se RustDesk viene dal suo MSI (anche dal nostro ZIP per GPO e Intune), «--uninstall» apre una finestra di conferma:
  # da SYSTEM non la vede nessuno e RustDesk resta. Il comando lo toglie in silenzio; l'MSI non puo' (due installazioni insieme): resta fermo
  $msiRd = @(Get-ChildItem -LiteralPath 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall' -ErrorAction SilentlyContinue | Where-Object {
    $_.PSChildName -match '^\{[0-9A-Fa-f-]{36}\}$' -and $_.GetValue('WindowsInstaller') -eq 1 -and $_.GetValue('DisplayName') -eq 'RustDesk' } | ForEach-Object { $_.PSChildName })
  try {
    if ($msiRd.Count) {
      if (-not $fmDentroMsi) { foreach ($g in $msiRd) { $q = Start-Process -FilePath "$env:windir\System32\msiexec.exe" -ArgumentList "/x $g /qn /norestart REBOOT=ReallySuppress" -PassThru; $null = $q.WaitForExit(300000) } }
    } else { $q = Start-Process -FilePath $rdExe -ArgumentList "--uninstall" -PassThru; $null = $q.WaitForExit(120000) }
  } catch {}
  for ($i = 0; $i -lt 30 -and -not ($msiRd.Count -and $fmDentroMsi) -and (Get-Service -Name RustDesk -ErrorAction SilentlyContinue); $i++) { Start-Sleep -Seconds 2 }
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

$body = @{ code = 'CODICEprova59abcdefgh'; id = $id; password = $accessPw; hostname = $env:COMPUTERNAME; old_id = $prima; segreto = $seg; info = $info; programma = $app } | ConvertTo-Json
try {
  $risp = Invoke-RestMethod -Method Post -Uri "http://localhost:8800/api/pc/registra" -ContentType "application/json; charset=utf-8" -Body ([Text.Encoding]::UTF8.GetBytes($body))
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
    [IO.File]::WriteAllText($gFile, [Text.Encoding]::UTF8.GetString([Convert]::FromBase64String('IyBGYXN0bWVkaWEgQXNzaXN0ZW56YSBSZW1vdGEgLSBjb250cm9sbG8gZ2lvcm5hbGllcm8gZGVsIFBDIChsYXZvcm8gMDkpLiBHaXJhIGNvbWUgU1lTVEVNIChVdGlsaXRhJyBkaSBwaWFuaWZpY2F6aW9uZSkuCiMgTWFuZGEgYWxsYSBjb25zb2xlIGkgZGF0aSBkZWwgUEMuIFNlIHVuIGFtbWluaXN0cmF0b3JlIGhhIGRlY2lzbyB1bmEgdmVyc2lvbmUgbnVvdmEgZGkgUnVzdERlc2ssIGxhIGluc3RhbGxhOgojIHNvbG8gZGFsIHNpdG8gdWZmaWNpYWxlIGRpIFJ1c3REZXNrIChpbmRpcml6em8gc2NyaXR0byBxdWkpLCBzb2xvIGNvbiBsJ2ltcHJvbnRhIGdpdXN0YSBlIGxhIGZpcm1hIGRpIFdpbmRvd3MgdmFsaWRhLAojIG1haSB1bmEgdmVyc2lvbmUgcGl1JyB2ZWNjaGlhLCBtYWkgZHVyYW50ZSB1biBjb2xsZWdhbWVudG8uIERhbGxhIGNvbnNvbGUgYXJyaXZhbm8gc29sbyBpbCBudW1lcm8gZSBsZSBpbXByb250ZS4KIyBMYXZvcm8gODM6IHN1aSBQQyBjb24gRmFzdG1lZGlhQXNzaXN0ZW56YSBhZ2dpb3JuYSBxdWVsbG8sIGNvbiBsZSBzdGVzc2UgcmVnb2xlOiBzb2xvIGRhbGxlIHJlbGVhc2UgZGkKIyBmYXN0bWVkaWEtY2xpZW50IChpbmRpcml6em8gc2NyaXR0byBxdWkpLCBzb2xvIGNvbiBsJ2ltcHJvbnRhIGdpdXN0YSAoaWwgcHJvZ3JhbW1hIG5vbiBlJyBmaXJtYXRvKSwgc3Rlc3NvIElEIGUgc2VydmVyLgokRXJyb3JBY3Rpb25QcmVmZXJlbmNlID0gIlN0b3AiCiRQcm9ncmVzc1ByZWZlcmVuY2UgPSAiU2lsZW50bHlDb250aW51ZSIKW05ldC5TZXJ2aWNlUG9pbnRNYW5hZ2VyXTo6U2VjdXJpdHlQcm90b2NvbCA9IFtOZXQuU2VjdXJpdHlQcm90b2NvbFR5cGVdOjpUbHMxMgojIGxhdm9ybyA4NCAoRGVjaXNpb25lIDk2KTogdmVyc2lvbmUgZGkgcXVlc3RvIHNjcmlwdC4gTG8gc2NyaXB0IGUnIGxvIHN0ZXNzbyBzdSB0dXR0aSBpIFBDOyBjb25zb2xlIGUgbnVtZXJvIGRlbCBzZXJ2ZXIKIyBzdGFubm8gaW4gZ2lyby5qc29uIGFjY2FudG8gKGNhcnRlbGxhIGRpIFNZU1RFTSkuIFNpIGFnZ2lvcm5hIGRhIHNvbG8sIHNvbG8gZGFsbGUgcmVsZWFzZSBkZWwgbm9zdHJvIEdpdEh1YiAoc290dG8pLgokZ2lyb1ZlciA9IDEKJG1hc3RlciA9ICdodHRwOi8vbG9jYWxob3N0Ojg4MDAnOyAkc2VkZSA9ICcxJwokZGlyID0gIiRlbnY6d2luZGlyXFN5c3RlbTMyXGNvbmZpZ1xzeXN0ZW1wcm9maWxlXEFwcERhdGFcTG9jYWxcRmFzdG1lZGlhIgokbG9nID0gSm9pbi1QYXRoICRkaXIgImdpcm8ubG9nIgpmdW5jdGlvbiBTY3JpdmkoJHQpIHsgdHJ5IHsgQWRkLUNvbnRlbnQgLUxpdGVyYWxQYXRoICRsb2cgLVZhbHVlICgiezB9IHsxfSIgLWYgKEdldC1EYXRlIC1Gb3JtYXQgJ3l5eXktTU0tZGQgSEg6bW06c3MnKSwgJHQpIH0gY2F0Y2gge30gfQp0cnkgeyBpZiAoKEdldC1JdGVtIC1MaXRlcmFsUGF0aCAkbG9nIC1FcnJvckFjdGlvbiBTdG9wKS5MZW5ndGggLWd0IDIwMEtCKSB7IFJlbW92ZS1JdGVtIC1MaXRlcmFsUGF0aCAkbG9nIC1Gb3JjZSB9IH0gY2F0Y2gge30KZnVuY3Rpb24gQ29sbGVnYXRvKCRwKSB7IHRyeSB7ICRpID0gR2V0LUl0ZW0gLUxpdGVyYWxQYXRoICRwIC1Gb3JjZSAtRXJyb3JBY3Rpb24gU3RvcDsgcmV0dXJuIFtib29sXSgkaS5BdHRyaWJ1dGVzIC1iYW5kIFtJTy5GaWxlQXR0cmlidXRlc106OlJlcGFyc2VQb2ludCkgfSBjYXRjaCB7IHJldHVybiAkZmFsc2UgfSB9CiRnakZpbGUgPSBKb2luLVBhdGggJGRpciAiZ2lyby5qc29uIgppZiAoJG1hc3Rlci5TdGFydHNXaXRoKCdfXycpIC1vciAkc2VkZS5TdGFydHNXaXRoKCdfXycpKSB7CiAgIyBzY3JpcHQgdWd1YWxlIHBlciB0dXR0aTogaSBkYXRpIGRlbCBQQyBkYSBnaXJvLmpzb24gKG1haSBkYSB1biBjb2xsZWdhbWVudG8pCiAgdHJ5IHsKICAgIGlmIChDb2xsZWdhdG8gJGdqRmlsZSkgeyB0aHJvdyAiZ2lyby5qc29uIGUnIHVuIGNvbGxlZ2FtZW50byIgfQogICAgJGdqID0gR2V0LUNvbnRlbnQgLUxpdGVyYWxQYXRoICRnakZpbGUgLVJhdyAtRXJyb3JBY3Rpb24gU3RvcCB8IENvbnZlcnRGcm9tLUpzb24KICAgIGlmICgiJCgkZ2oubWFzdGVyKSIgLWNtYXRjaCAnXmh0dHBzPzovL1tBLVphLXowLTkuLV0rKDpbMC05XXsxLDV9KT8kJykgeyAkbWFzdGVyID0gIiQoJGdqLm1hc3RlcikiIH0gICAjIGh0dHA6IGRlbW8gZSBwcm92ZQogICAgaWYgKCIkKCRnai5zZWRlKSIgLWNtYXRjaCAnXlswLTldezEsOX0kJykgeyAkc2VkZSA9ICIkKCRnai5zZWRlKSIgfQogIH0gY2F0Y2gge30KICBpZiAoJG1hc3Rlci5TdGFydHNXaXRoKCdfXycpIC1vciAkc2VkZS5TdGFydHNXaXRoKCdfXycpKSB7IFNjcml2aSAibWFuY2EgZ2lyby5qc29uOiBuaWVudGUgZGEgZmFyZSAocmlsYW5jaWFyZSBpbCBjb21hbmRvIGRlbGwnYWNjZXNzbyBkaXJldHRvKSI7IHJldHVybiB9Cn0gZWxzZSB7CiAgIyBzY3JpcHQgY29sIG5vbWUgZGVsbGEgY29uc29sZSBkZW50cm8gKGNvbWFuZG8gbyBNU0kpOiBzY3JpdmUgZ2lyby5qc29uIHBlciBxdWFuZG8gc2kgYWdnaW9ybmVyYScgYSBxdWVsbG8gdWd1YWxlIHBlciB0dXR0aS4KICAjIFNlbXByZSwgbm9uIHNvbG8gc2UgbWFuY2E6IHVuIFBDIHBhc3NhdG8gYSB1biBhbHRybyBzZXJ2ZXIgY29sIGNvbWFuZG8gZGV2ZSBhdmVyZSBpIGRhdGkgZGVsIHNlcnZlciBkaSBhZGVzc28KICB0cnkgeyBpZiAoLW5vdCAoQ29sbGVnYXRvICRkaXIpIC1hbmQgLW5vdCAoQ29sbGVnYXRvICRnakZpbGUpKSB7IFtJTy5GaWxlXTo6V3JpdGVBbGxUZXh0KCRnakZpbGUsIChAeyBtYXN0ZXIgPSAkbWFzdGVyOyBzZWRlID0gJHNlZGUgfSB8IENvbnZlcnRUby1Kc29uIC1Db21wcmVzcykpIH0gfSBjYXRjaCB7fQp9CiRzZWdGaWxlID0gSm9pbi1QYXRoICRkaXIgInBjLXNlZ3JldG8udHh0IgokZXhlID0gSm9pbi1QYXRoICRlbnY6UHJvZ3JhbUZpbGVzICJSdXN0RGVza1xydXN0ZGVzay5leGUiCiMgbGF2b3JvIDU5OiBjb2wgcHJvZ3JhbW1hIGNvbCBtYXJjaGlvIHNpIGxlZ2dvbm8gaSBkYXRpIGRhIEZhc3RtZWRpYUFzc2lzdGVuemEgKGxhdm9ybyA4MzogZSBzaSBhZ2dpb3JuYSBxdWVsbG8pCiRmbSA9IEpvaW4tUGF0aCAkZW52OlByb2dyYW1GaWxlcyAiRmFzdG1lZGlhQXNzaXN0ZW56YVxGYXN0bWVkaWFBc3Npc3RlbnphLmV4ZSIKJGNvbk1hcmNoaW8gPSBUZXN0LVBhdGggLUxpdGVyYWxQYXRoICRmbQppZiAoJGNvbk1hcmNoaW8gLWFuZCAoVGVzdC1QYXRoIC1MaXRlcmFsUGF0aCAkZXhlKSkgewogICMgY29tZSBpbCBjb21hbmRvOiBzZSBjJ2UnIGFuY2hlIFJ1c3REZXNrIGNvbiB1biBhbHRybyBJRCwgaWwgcHJvZ3JhbW1hIHJlZ2lzdHJhdG8gaW4gY29uc29sZSBlJyBSdXN0RGVzawogICRpZFJkID0gIiI7ICRpZEZtID0gIiIKICB0cnkgeyAkaWRSZCA9ICgoJiAkZXhlIC0tZ2V0LWlkIHwgT3V0LVN0cmluZykuVHJpbSgpKSAtcmVwbGFjZSAnW14wLTldJywgJycgfSBjYXRjaCB7fQogIHRyeSB7ICRpZEZtID0gKCgmICRmbSAtLWdldC1pZCB8IE91dC1TdHJpbmcpLlRyaW0oKSkgLXJlcGxhY2UgJ1teMC05XScsICcnIH0gY2F0Y2gge30KICBpZiAoJGlkUmQgLWFuZCAkaWRGbSAtbmUgJGlkUmQpIHsgJGNvbk1hcmNoaW8gPSAkZmFsc2UgfQp9CmlmICgkY29uTWFyY2hpbykgeyAkZXhlID0gJGZtIH0KIyBsYXZvcm8gODM6IHJlbGVhc2UgZGkgRmFzdG1lZGlhQXNzaXN0ZW56YSBpbnN0YWxsYXRhLCBkYWwgc2Vnbm8gY2hlIGxhc2NpYW5vIGNvbWFuZG8gZSBNU0kgKHVuIGNvbGxlZ2FtZW50byBub24gc2kgbGVnZ2UpCiRzZWdub1JlbCA9IEpvaW4tUGF0aCAkZW52OlByb2dyYW1EYXRhICJGYXN0bWVkaWFccHJvZ3JhbW1hLXJlbGVhc2UudHh0IgpmdW5jdGlvbiBDb2xsZWdhbWVudG8oJHApIHsgdHJ5IHsgJGkgPSBHZXQtSXRlbSAtTGl0ZXJhbFBhdGggJHAgLUZvcmNlIC1FcnJvckFjdGlvbiBTdG9wOyByZXR1cm4gW2Jvb2xdKCRpLkF0dHJpYnV0ZXMgLWJhbmQgW0lPLkZpbGVBdHRyaWJ1dGVzXTo6UmVwYXJzZVBvaW50KSB9IGNhdGNoIHsgcmV0dXJuICRmYWxzZSB9IH0KIyBjYXJ0ZWxsYSBkaSBTWVNURU0gbyBkZWdsaSBhbW1pbmlzdHJhdG9yaSAoY29tZSBGbS1GaWRhdG8gZGVsIGNvbWFuZG8pLCBub24gdW4gY29sbGVnYW1lbnRvCmZ1bmN0aW9uIEZpZGF0YSgkcCkgeyBpZiAoLW5vdCAoVGVzdC1QYXRoIC1MaXRlcmFsUGF0aCAkcCkgLW9yIChDb2xsZWdhbWVudG8gJHApKSB7IHJldHVybiAkZmFsc2UgfTsgdHJ5IHsgJG8gPSAoR2V0LUFjbCAtTGl0ZXJhbFBhdGggJHAgLUVycm9yQWN0aW9uIFN0b3ApLkdldE93bmVyKFtTZWN1cml0eS5QcmluY2lwYWwuU2VjdXJpdHlJZGVudGlmaWVyXSkuVmFsdWUgfSBjYXRjaCB7IHJldHVybiAkZmFsc2UgfTsgcmV0dXJuIChAKCdTLTEtNS0xOCcsICdTLTEtNS0zMi01NDQnKSAtY29udGFpbnMgJG8pIH0KZnVuY3Rpb24gTGVnZ2lSZWxlYXNlIHsKICB0cnkgewogICAgaWYgKChDb2xsZWdhbWVudG8gJHNlZ25vUmVsKSAtb3IgLW5vdCAoRmlkYXRhIChTcGxpdC1QYXRoIC1QYXJlbnQgJHNlZ25vUmVsKSkgLW9yIC1ub3QgKFRlc3QtUGF0aCAtTGl0ZXJhbFBhdGggJHNlZ25vUmVsKSkgeyByZXR1cm4gIiIgfQogICAgJHIgPSAoR2V0LUNvbnRlbnQgLUxpdGVyYWxQYXRoICRzZWdub1JlbCAtUmF3IC1FcnJvckFjdGlvbiBTdG9wKS5UcmltKCkKICAgIGlmICgkciAtY21hdGNoICdedlswLTldezEsM31cLlswLTldezEsM31cLlswLTldezEsM30tZm1bMC05XXsxLDR9XHonKSB7IHJldHVybiAkciB9CiAgfSBjYXRjaCB7fQogIHJldHVybiAiIgp9CmZ1bmN0aW9uIFZlcnNpb25lUmVsKCRyKSB7IGlmICgiJHIiIC1jbWF0Y2ggJ152KFswLTldezEsM30pXC4oWzAtOV17MSwzfSlcLihbMC05XXsxLDN9KS1mbShbMC05XXsxLDR9KVx6JykgeyByZXR1cm4gW3ZlcnNpb25dKCJ7MH0uezF9LnsyfS57M30iIC1mICRtYXRjaGVzWzFdLCAkbWF0Y2hlc1syXSwgJG1hdGNoZXNbM10sICRtYXRjaGVzWzRdKSB9OyByZXR1cm4gJG51bGwgfQokcmVsRm0gPSAkKGlmICgkY29uTWFyY2hpbykgeyBMZWdnaVJlbGVhc2UgfSBlbHNlIHsgIiIgfSkKaWYgKC1ub3QgKFRlc3QtUGF0aCAtTGl0ZXJhbFBhdGggJHNlZ0ZpbGUpIC1vciAtbm90IChUZXN0LVBhdGggLUxpdGVyYWxQYXRoICRleGUpKSB7IFNjcml2aSAibWFuY2EgUnVzdERlc2sgbyBpbCBzZWdyZXRvIGRlbCBQQzogbmllbnRlIGRhIGZhcmUiOyByZXR1cm4gfQokc2VnID0gKChHZXQtQ29udGVudCAtTGl0ZXJhbFBhdGggJHNlZ0ZpbGUgLVJhdykgLXJlcGxhY2UgJ1teQS1aYS16MC05Xy1dJywgJycpCiRpZCA9ICIiCnRyeSB7ICRpZCA9ICgoJiAkZXhlIC0tZ2V0LWlkIHwgT3V0LVN0cmluZykuVHJpbSgpKSAtcmVwbGFjZSAnW14wLTldJywgJycgfSBjYXRjaCB7fQppZiAoLW5vdCAkaWQpIHsgdHJ5IHsgJGlkID0gKChHZXQtQ29udGVudCAtTGl0ZXJhbFBhdGggKEpvaW4tUGF0aCAkZGlyICJwYy1pZC50eHQiKSAtUmF3KSAtcmVwbGFjZSAnW14wLTldJywgJycpIH0gY2F0Y2gge30gfQpmdW5jdGlvbiBWZXJzaW9uZVJEIHsgdHJ5IHsgJHYgPSAoR2V0LUl0ZW0gLUxpdGVyYWxQYXRoICRleGUpLlZlcnNpb25JbmZvLlByb2R1Y3RWZXJzaW9uOyBpZiAoIiR2IiAtY21hdGNoICdeWzAtOV17MSwzfVwuWzAtOV17MSwzfVwuWzAtOV17MSwzfScpIHsgcmV0dXJuICRtYXRjaGVzWzBdIH0gfSBjYXRjaCB7fTsgcmV0dXJuICIiIH0KJHZlclJEID0gVmVyc2lvbmVSRAokbXNpID0gJGZhbHNlCnRyeSB7ICRrID0gR2V0LUl0ZW1Qcm9wZXJ0eSAnSEtMTTpcU09GVFdBUkVcTWljcm9zb2Z0XFdpbmRvd3NcQ3VycmVudFZlcnNpb25cVW5pbnN0YWxsXFJ1c3REZXNrJyAtRXJyb3JBY3Rpb24gU3RvcDsgJG1zaSA9ICgkay5XaW5kb3dzSW5zdGFsbGVyIC1lcSAxKSB9IGNhdGNoIHt9CiRpbmZvID0gQHt9CiMgaW5mb3JtYXppb25pIGRlbCBQQyBwZXIgbGEgc2NoZWRhIGluIGNvbnNvbGUgKHNvbGEgbGV0dHVyYTogaGFyZHdhcmUsIHNpc3RlbWEsIGxpY2VuemUsIGRpc2NoaTsgbmllbnRlIGZpbGUgcGVyc29uYWxpKQp0cnkgeyAkY3MgPSBHZXQtQ2ltSW5zdGFuY2UgV2luMzJfQ29tcHV0ZXJTeXN0ZW07ICRpbmZvLnByb2R1dHRvcmUgPSAiJCgkY3MuTWFudWZhY3R1cmVyKSI7ICRpbmZvLm1vZGVsbG8gPSAiJCgkY3MuTW9kZWwpIjsgJGluZm8ucmFtID0gIiQoW21hdGhdOjpSb3VuZCgkY3MuVG90YWxQaHlzaWNhbE1lbW9yeS8xR0IsMSkpIEdCIjsgJGluZm8uZG9taW5pbyA9ICIkKCRjcy5Eb21haW4pIiB9IGNhdGNoIHt9CnRyeSB7ICRpbmZvLnNlcmlhbGUgPSAiJCgoR2V0LUNpbUluc3RhbmNlIFdpbjMyX0JJT1MpLlNlcmlhbE51bWJlcikiIH0gY2F0Y2gge30KdHJ5IHsgJG9zID0gR2V0LUNpbUluc3RhbmNlIFdpbjMyX09wZXJhdGluZ1N5c3RlbTsgJGluZm8uc2lzdGVtYSA9ICIkKCRvcy5DYXB0aW9uKSI7ICRpbmZvLnZlcnNpb25lID0gIiQoJG9zLlZlcnNpb24pIGJ1aWxkICQoJG9zLkJ1aWxkTnVtYmVyKSIKICAgICAgJGluZm8uaW5zdGFsbGF0byA9ICRvcy5JbnN0YWxsRGF0ZS5Ub1N0cmluZygnZGQvTU0veXl5eScpOyAkaW5mby5hdnZpbyA9ICRvcy5MYXN0Qm9vdFVwVGltZS5Ub1N0cmluZygnZGQvTU0veXl5eSBISDptbScpIH0gY2F0Y2gge30KdHJ5IHsgJGR2ID0gKEdldC1JdGVtUHJvcGVydHkgJ0hLTE06XFNPRlRXQVJFXE1pY3Jvc29mdFxXaW5kb3dzIE5UXEN1cnJlbnRWZXJzaW9uJykuRGlzcGxheVZlcnNpb247IGlmICgkZHYpIHsgJGluZm8udmVyc2lvbmUgPSAiJGR2ICgkKCRpbmZvLnZlcnNpb25lKSkiIH0gfSBjYXRjaCB7fQp0cnkgeyAkaW5mby5jcHUgPSAiJCgoR2V0LUNpbUluc3RhbmNlIFdpbjMyX1Byb2Nlc3NvciB8IFNlbGVjdC1PYmplY3QgLUZpcnN0IDEpLk5hbWUpIi5UcmltKCkgfSBjYXRjaCB7fQp0cnkgeyAkaW5mby5kaXNjaGkgPSAoQChHZXQtQ2ltSW5zdGFuY2UgV2luMzJfTG9naWNhbERpc2sgLUZpbHRlciAiRHJpdmVUeXBlPTMiIHwgRm9yRWFjaC1PYmplY3QgeyAiJCgkXy5EZXZpY2VJRCkgJChbbWF0aF06OlJvdW5kKCRfLkZyZWVTcGFjZS8xR0IpKSBHQiBsaWJlcmkgc3UgJChbbWF0aF06OlJvdW5kKCRfLlNpemUvMUdCKSkgR0IiIH0pIC1qb2luICc7ICcpIH0gY2F0Y2gge30KJHN0YXRvTGljID0gQCgnbm9uIGF0dGl2YXRvJywgJ2F0dGl2YXRvJywgJ3BlcmlvZG8gZGkgcHJvdmEnLCAncGVyaW9kbyBkaSB0b2xsZXJhbnphJywgJ25vbiBvcmlnaW5hbGUnLCAnZGEgYXR0aXZhcmUnLCAndG9sbGVyYW56YSBlc3Rlc2EnKQp0cnkgewogICRsaWMgPSBAKEdldC1DaW1JbnN0YW5jZSBTb2Z0d2FyZUxpY2Vuc2luZ1Byb2R1Y3QgLUZpbHRlciAiUGFydGlhbFByb2R1Y3RLZXkgSVMgTk9UIE5VTEwiKQogICR3ID0gJGxpYyB8IFdoZXJlLU9iamVjdCB7ICRfLkFwcGxpY2F0aW9uSUQgLWVxICc1NWM5MjczNC1kNjgyLTRkNzEtOTgzZS1kNmVjM2YxNjA1OWYnIH0gfCBTZWxlY3QtT2JqZWN0IC1GaXJzdCAxCiAgaWYgKCR3KSB7ICRpbmZvLmxpY2VuemFfd2luZG93cyA9ICIkKCRzdGF0b0xpY1tbaW50XSR3LkxpY2Vuc2VTdGF0dXNdKSDCtyAkKCgkdy5EZXNjcmlwdGlvbiAtc3BsaXQgJywnKVsxXSkgwrcgY2hpYXZlIOKApiQoJHcuUGFydGlhbFByb2R1Y3RLZXkpIi5UcmltKCkgfQogICRvID0gQCgkbGljIHwgV2hlcmUtT2JqZWN0IHsgJF8uQXBwbGljYXRpb25JRCAtZXEgJzBmZjFjZTE1LWE5ODktNDc5ZC1hZjQ2LWYyNzVjNjM3MDY2MycgfSB8IEZvckVhY2gtT2JqZWN0IHsgIiQoKCRfLk5hbWUgLXNwbGl0ICcsJylbMF0pOiAkKCRzdGF0b0xpY1tbaW50XSRfLkxpY2Vuc2VTdGF0dXNdKSDCtyBjaGlhdmUg4oCmJCgkXy5QYXJ0aWFsUHJvZHVjdEtleSkiIH0pCiAgaWYgKCRvLkNvdW50KSB7ICRpbmZvLmxpY2VuemFfb2ZmaWNlID0gKCRvIC1qb2luICc7ICcpIH0KfSBjYXRjaCB7fQp0cnkgeyAkYzJyID0gR2V0LUl0ZW1Qcm9wZXJ0eSAnSEtMTTpcU09GVFdBUkVcTWljcm9zb2Z0XE9mZmljZVxDbGlja1RvUnVuXENvbmZpZ3VyYXRpb24nIC1FcnJvckFjdGlvbiBTdG9wCiAgICAgICRpbmZvLm9mZmljZSA9ICIkKCRjMnIuUHJvZHVjdFJlbGVhc2VJZHMpICQoJGMyci5WZXJzaW9uVG9SZXBvcnQpIi5UcmltKCkgfSBjYXRjaCB7fQp0cnkgeyAkYXYgPSBAKEdldC1DaW1JbnN0YW5jZSAtTmFtZXNwYWNlIHJvb3QvU2VjdXJpdHlDZW50ZXIyIC1DbGFzc05hbWUgQW50aVZpcnVzUHJvZHVjdCAtRXJyb3JBY3Rpb24gU3RvcCB8IEZvckVhY2gtT2JqZWN0IHsgJF8uZGlzcGxheU5hbWUgfSk7IGlmICgkYXYuQ291bnQpIHsgJGluZm8uYW50aXZpcnVzID0gKCRhdiAtam9pbiAnLCAnKSB9IH0gY2F0Y2gge30KdHJ5IHsgJGhmID0gR2V0LUhvdEZpeCB8IFdoZXJlLU9iamVjdCB7ICRfLkluc3RhbGxlZE9uIH0gfCBTb3J0LU9iamVjdCBJbnN0YWxsZWRPbiAtRGVzY2VuZGluZyB8IFNlbGVjdC1PYmplY3QgLUZpcnN0IDE7IGlmICgkaGYpIHsgJGluZm8udWx0aW1vX2FnZ2lvcm5hbWVudG8gPSAiJCgkaGYuSG90Rml4SUQpIGRlbCAkKCRoZi5JbnN0YWxsZWRPbi5Ub1N0cmluZygnZGQvTU0veXl5eScpKSIgfSB9IGNhdGNoIHt9CnRyeSB7ICRpbmZvLmlwID0gKEAoR2V0LU5ldElQQWRkcmVzcyAtQWRkcmVzc0ZhbWlseSBJUHY0IC1FcnJvckFjdGlvbiBTdG9wIHwgV2hlcmUtT2JqZWN0IHsgJF8uSVBBZGRyZXNzIC1ub3RsaWtlICcxMjcuKicgLWFuZCAkXy5JUEFkZHJlc3MgLW5vdGxpa2UgJzE2OS4yNTQuKicgfSB8IEZvckVhY2gtT2JqZWN0IHsgJF8uSVBBZGRyZXNzIH0pIC1qb2luICcsICcpIH0gY2F0Y2gge30KCiMgaW4gcGl1JyByaXNwZXR0byBhbCBjb21hbmRvOiBzdGF0byBkZWxsJ2FudGl2aXJ1cywgYWdnaW9ybmFtZW50aSBtYW5jYW50aSwgQml0TG9ja2VyLCBhbW1pbmlzdHJhdG9yaSwgcHJvZ3JhbW1pCnRyeSB7CiAgJHN0ID0gQChHZXQtQ2ltSW5zdGFuY2UgLU5hbWVzcGFjZSByb290L1NlY3VyaXR5Q2VudGVyMiAtQ2xhc3NOYW1lIEFudGlWaXJ1c1Byb2R1Y3QgLUVycm9yQWN0aW9uIFN0b3AgfCBGb3JFYWNoLU9iamVjdCB7CiAgICAkaCA9ICd7MDp4Nn0nIC1mIFtpbnRdJF8ucHJvZHVjdFN0YXRlCiAgICAkb24gPSBAKCcxMCcsICcxMScpIC1jb250YWlucyAkaC5TdWJzdHJpbmcoMiwgMik7ICRhZ2cgPSAkaC5TdWJzdHJpbmcoNCwgMikgLWVxICcwMCcKICAgICIkKCRfLmRpc3BsYXlOYW1lKTogIiArICQoaWYgKC1ub3QgJG9uKSB7ICdzcGVudG8nIH0gZWxzZWlmICgtbm90ICRhZ2cpIHsgJ25vbiBhZ2dpb3JuYXRvJyB9IGVsc2UgeyAnYXR0aXZvIGUgYWdnaW9ybmF0bycgfSkgfSkKICBpZiAoJHN0LkNvdW50KSB7CiAgICBpZiAoJHN0IC1tYXRjaCAnYXR0aXZvIGUgYWdnaW9ybmF0bycpIHsgJGluZm8uYW50aXZpcnVzX3N0YXRvID0gImF0dGl2byBlIGFnZ2lvcm5hdG8gKCIgKyAoJHN0IC1qb2luICc7ICcpICsgIikiIH0KICAgIGVsc2VpZiAoJHN0IC1tYXRjaCAnbm9uIGFnZ2lvcm5hdG8nKSB7ICRpbmZvLmFudGl2aXJ1c19zdGF0byA9ICJub24gYWdnaW9ybmF0byAoIiArICgkc3QgLWpvaW4gJzsgJykgKyAiKSIgfQogICAgZWxzZSB7ICRpbmZvLmFudGl2aXJ1c19zdGF0byA9ICJzcGVudG8gKCIgKyAoJHN0IC1qb2luICc7ICcpICsgIikiIH0KICB9Cn0gY2F0Y2gge30KdHJ5IHsKICAkcmljZXJjYSA9IChOZXctT2JqZWN0IC1Db21PYmplY3QgTWljcm9zb2Z0LlVwZGF0ZS5TZXNzaW9uKS5DcmVhdGVVcGRhdGVTZWFyY2hlcigpLlNlYXJjaCgiSXNJbnN0YWxsZWQ9MCBhbmQgSXNIaWRkZW49MCBhbmQgVHlwZT0nU29mdHdhcmUnIikKICAkbiA9ICRyaWNlcmNhLlVwZGF0ZXMuQ291bnQ7ICR0aXQgPSBAKCkKICBmb3IgKCRpID0gMDsgJGkgLWx0IFttYXRoXTo6TWluKCRuLCA1KTsgJGkrKykgeyAkdGl0ICs9ICRyaWNlcmNhLlVwZGF0ZXMuSXRlbSgkaSkuVGl0bGUgfQogICRpbmZvLmFnZ2lvcm5hbWVudGlfbWFuY2FudGkgPSAkKGlmICgkbikgeyAiJCgkbik6ICIgKyAoJHRpdCAtam9pbiAnOyAnKSB9IGVsc2UgeyAibmVzc3VubyIgfSkKfSBjYXRjaCB7fQp0cnkgewogICRibCA9IEAoR2V0LUNpbUluc3RhbmNlIC1OYW1lc3BhY2Ugcm9vdC9jaW12Mi9TZWN1cml0eS9NaWNyb3NvZnRWb2x1bWVFbmNyeXB0aW9uIC1DbGFzc05hbWUgV2luMzJfRW5jcnlwdGFibGVWb2x1bWUgLUVycm9yQWN0aW9uIFN0b3AgfCBXaGVyZS1PYmplY3QgeyAkXy5Ecml2ZUxldHRlciB9IHwgRm9yRWFjaC1PYmplY3QgeyAiJCgkXy5Ecml2ZUxldHRlcikgIiArICQoaWYgKCRfLlByb3RlY3Rpb25TdGF0dXMgLWVxIDEpIHsgJ2NpZnJhdG8nIH0gZWxzZSB7ICdub24gY2lmcmF0bycgfSkgfSkKICBpZiAoJGJsLkNvdW50KSB7ICRpbmZvLmJpdGxvY2tlciA9ICgkYmwgLWpvaW4gJzsgJykgfQp9IGNhdGNoIHt9CnRyeSB7ICRpbmZvLmFkbWluX2xvY2FsaSA9IChAKEdldC1Mb2NhbEdyb3VwTWVtYmVyIC1TSUQgJ1MtMS01LTMyLTU0NCcgLUVycm9yQWN0aW9uIFN0b3AgfCBGb3JFYWNoLU9iamVjdCB7ICRfLk5hbWUgfSkgLWpvaW4gJywgJykgfSBjYXRjaCB7CiAgdHJ5IHsKICAgICRnID0gKE5ldy1PYmplY3QgU2VjdXJpdHkuUHJpbmNpcGFsLlNlY3VyaXR5SWRlbnRpZmllciAnUy0xLTUtMzItNTQ0JykuVHJhbnNsYXRlKFtTZWN1cml0eS5QcmluY2lwYWwuTlRBY2NvdW50XSkuVmFsdWUuU3BsaXQoJ1wnKVstMV0KICAgICRpbmZvLmFkbWluX2xvY2FsaSA9IChAKChbQURTSV0iV2luTlQ6Ly8uLyRnLGdyb3VwIikucHNiYXNlLkludm9rZSgnTWVtYmVycycpIHwgRm9yRWFjaC1PYmplY3QgeyAkXy5HZXRUeXBlKCkuSW52b2tlTWVtYmVyKCdOYW1lJywgJ0dldFByb3BlcnR5JywgJG51bGwsICRfLCAkbnVsbCkgfSkgLWpvaW4gJywgJykKICB9IGNhdGNoIHt9Cn0KJHByb2cgPSBAKCkKZm9yZWFjaCAoJGNoaWF2ZSBpbiBAKCdIS0xNOlxTT0ZUV0FSRVxNaWNyb3NvZnRcV2luZG93c1xDdXJyZW50VmVyc2lvblxVbmluc3RhbGxcKicsICdIS0xNOlxTT0ZUV0FSRVxXT1c2NDMyTm9kZVxNaWNyb3NvZnRcV2luZG93c1xDdXJyZW50VmVyc2lvblxVbmluc3RhbGxcKicpKSB7CiAgJHByb2cgKz0gQChHZXQtSXRlbVByb3BlcnR5ICRjaGlhdmUgLUVycm9yQWN0aW9uIFNpbGVudGx5Q29udGludWUgfCBXaGVyZS1PYmplY3QgeyAkXy5EaXNwbGF5TmFtZSAtYW5kIC1ub3QgJF8uU3lzdGVtQ29tcG9uZW50IC1hbmQgLW5vdCAkXy5QYXJlbnRLZXlOYW1lIH0gfCBGb3JFYWNoLU9iamVjdCB7ICgiJCgkXy5EaXNwbGF5TmFtZSkgJCgkXy5EaXNwbGF5VmVyc2lvbikiKS5UcmltKCkgfSkKfQokcHJvZyA9IEAoJHByb2cgfCBTb3J0LU9iamVjdCAtVW5pcXVlIHwgU2VsZWN0LU9iamVjdCAtRmlyc3QgNTAwKQpmdW5jdGlvbiBNYW5kYSgkY29ycG8pIHsKICAkaiA9ICRjb3JwbyB8IENvbnZlcnRUby1Kc29uIC1EZXB0aCA0IC1Db21wcmVzcwogIHJldHVybiBJbnZva2UtUmVzdE1ldGhvZCAtTWV0aG9kIFBvc3QgLVVyaSAiJG1hc3Rlci9hcGkvcGMvZ2lybyIgLUNvbnRlbnRUeXBlICJhcHBsaWNhdGlvbi9qc29uOyBjaGFyc2V0PXV0Zi04IiAtQm9keSAoW1RleHQuRW5jb2RpbmddOjpVVEY4LkdldEJ5dGVzKCRqKSkgLVRpbWVvdXRTZWMgMTIwCn0KdHJ5IHsKICAkcmlzcCA9IE1hbmRhIEB7IHNlZGUgPSAkc2VkZTsgZ2lybyA9ICRnaXJvVmVyOyBpZCA9ICRpZDsgc2VncmV0byA9ICRzZWc7IHNpc3RlbWEgPSAnd2luZG93cyc7IHZlcnNpb25lID0gJHZlclJEOyBmb3JtYXRvID0gJChpZiAoJG1zaSkgeyAnbXNpJyB9IGVsc2UgeyAnZXhlJyB9KTsgcHJvZ3JhbW1hID0gJChpZiAoJGNvbk1hcmNoaW8pIHsgJ0Zhc3RtZWRpYUFzc2lzdGVuemEnIH0gZWxzZSB7ICdSdXN0RGVzaycgfSk7IHJlbGVhc2UgPSAkcmVsRm07IGluZm8gPSAkaW5mbzsgcHJvZ3JhbW1pID0gJHByb2cgfQp9IGNhdGNoIHsgU2NyaXZpICJjb25zb2xlIG5vbiByYWdnaXVuZ2liaWxlIG8gcmljaGllc3RhIHJpZml1dGF0YTogJCgkXy5FeGNlcHRpb24uTWVzc2FnZSkgJCgkXy5FcnJvckRldGFpbHMuTWVzc2FnZSkiOyByZXR1cm4gfQojIGxhdm9ybyA4NDogc2NyaXB0IG51b3ZvIHBlciBpbCBwcm9zc2ltbyBnaXJvLiBTb2xvIGRhbGxlIHJlbGVhc2UgZ2lyby12TiBkZWwgbm9zdHJvIEdpdEh1YiAoaW5kaXJpenpvIHNjcml0dG8gcXVpKSwgc29sbyBjb24KIyBsJ2ltcHJvbnRhIGNoZSBkaWNlIGxhIGNvbnNvbGUsIG1haSB1bmEgdmVyc2lvbmUgcGl1JyB2ZWNjaGlhOyBzaSBzb3N0aXR1aXNjZSBkb3BvIGlsIGNvbnRyb2xsbywgbWFpIGRlbnRybyB1biBjb2xsZWdhbWVudG8KdHJ5IHsKICAkc3IgPSAiJCgkcmlzcC5zY3JpcHQucmVsZWFzZSkiOyAkc3MgPSAiJCgkcmlzcC5zY3JpcHQuc2hhMjU2KSIKICBpZiAoJHNyIC1jbWF0Y2ggJ15naXJvLXYoWzAtOV17MSw0fSlceicgLWFuZCBbaW50XSRtYXRjaGVzWzFdIC1ndCAkZ2lyb1ZlciAtYW5kICRzcyAtY21hdGNoICdeWzAtOWEtZkEtRl17NjR9XHonKSB7CiAgICAkbWUgPSBKb2luLVBhdGggJGRpciAiZ2lyby5wczEiCiAgICAkbnVvdm8gPSBKb2luLVBhdGggJGRpciAiZ2lyby5wczEubnVvdm8iCiAgICBpZiAoKENvbGxlZ2F0byAkZGlyKSAtb3IgKENvbGxlZ2F0byAkbWUpKSB7IHRocm93ICJjYXJ0ZWxsYSBvIHNjcmlwdCBjb2xsZWdhdGkgYWx0cm92ZSIgfQogICAgaWYgKC1ub3QgKFRlc3QtUGF0aCAtTGl0ZXJhbFBhdGggJGdqRmlsZSkpIHsgdGhyb3cgIm1hbmNhIGdpcm8uanNvbjogbG8gc2NyaXB0IG51b3ZvIG5vbiBzYXByZWJiZSBhIGNoZSBjb25zb2xlIHBhcmxhcmUiIH0KICAgIFJlbW92ZS1JdGVtIC1MaXRlcmFsUGF0aCAkbnVvdm8gLUZvcmNlIC1FcnJvckFjdGlvbiBTaWxlbnRseUNvbnRpbnVlCiAgICBJbnZva2UtV2ViUmVxdWVzdCAtVXJpICJodHRwczovL2dpdGh1Yi5jb20vU2ltb25lQ2FsYW1pdGEyMC9mYXN0bWVkaWEtY2xpZW50L3JlbGVhc2VzL2Rvd25sb2FkLyRzci9naXJvLnBzMSIgLU91dEZpbGUgJG51b3ZvIC1Vc2VCYXNpY1BhcnNpbmcgLVRpbWVvdXRTZWMgMTIwCiAgICBpZiAoKEdldC1GaWxlSGFzaCAtTGl0ZXJhbFBhdGggJG51b3ZvIC1BbGdvcml0aG0gU0hBMjU2KS5IYXNoIC1uZSAkc3MuVG9VcHBlcigpKSB7IFJlbW92ZS1JdGVtIC1MaXRlcmFsUGF0aCAkbnVvdm8gLUZvcmNlIC1FcnJvckFjdGlvbiBTaWxlbnRseUNvbnRpbnVlOyB0aHJvdyAiaW1wcm9udGEgZGl2ZXJzYSIgfQogICAgTW92ZS1JdGVtIC1MaXRlcmFsUGF0aCAkbnVvdm8gLURlc3RpbmF0aW9uICRtZSAtRm9yY2UKICAgIFNjcml2aSAic2NyaXB0IGRlbCBjb250cm9sbG8gYWdnaW9ybmF0byBhICRzciAodmFsZSBkYWwgcHJvc3NpbW8gZ2lybykiCiAgfQp9IGNhdGNoIHsgU2NyaXZpICJzY3JpcHQgZGVsIGNvbnRyb2xsbyBub24gYWdnaW9ybmF0bzogJCgkXy5FeGNlcHRpb24uTWVzc2FnZSkiIH0KJHYgPSAiJCgkcmlzcC52ZXJzaW9uZSkiCmlmICgkY29uTWFyY2hpbykgewogICMgbGF2b3JvIDgzOiBhZ2dpb3JuYW1lbnRvIGRpIEZhc3RtZWRpYUFzc2lzdGVuemEuIE1haSBsYSB2ZXJzaW9uZSBkaSBSdXN0RGVzayBxdWk6IGlsIFBDIHJlc3RhIEZhc3RtZWRpYUFzc2lzdGVuemEKICAkcmVsID0gIiQoJHJpc3AubWFyY2hpby5yZWxlYXNlKSIKICBpZiAoLW5vdCAkcmVsKSB7IFNjcml2aSAiZGF0aSBtYW5kYXRpIChGYXN0bWVkaWFBc3Npc3RlbnphICR2ZXJSRCAkcmVsRm0pIjsgcmV0dXJuIH0KICBmdW5jdGlvbiBFc2l0b0ZtKCRzdGF0bywgJGRldCkgewogICAgU2NyaXZpICJhZ2dpb3JuYW1lbnRvIGRpIEZhc3RtZWRpYUFzc2lzdGVuemEgYSAkKCRyZWwpOiAkc3RhdG8gJGRldCIKICAgIHRyeSB7IE1hbmRhIEB7IHNlZGUgPSAkc2VkZTsgZ2lybyA9ICRnaXJvVmVyOyBpZCA9ICRpZDsgc2VncmV0byA9ICRzZWc7IHNpc3RlbWEgPSAnd2luZG93cyc7IHZlcnNpb25lID0gKFZlcnNpb25lUkQpOyBwcm9ncmFtbWEgPSAnRmFzdG1lZGlhQXNzaXN0ZW56YSc7IHJlbGVhc2UgPSAoTGVnZ2lSZWxlYXNlKTsgZXNpdG8gPSBAeyBzdGF0byA9ICRzdGF0bzsgdmVyc2lvbmUgPSAkcmVsOyBkZXR0YWdsaW8gPSAiJGRldCIgfSB9IHwgT3V0LU51bGwgfSBjYXRjaCB7fQogIH0KICAkbnVvdmEgPSBWZXJzaW9uZVJlbCAkcmVsCiAgaWYgKC1ub3QgJG51b3ZhKSB7ICRyZWwgPSAiIjsgRXNpdG9GbSAnZXJyb3JlJyAncmVsZWFzZSBub24gdmFsaWRhJzsgcmV0dXJuIH0KICAkYmFzZSA9ICJ7MH0uezF9LnsyfSIgLWYgJG51b3ZhLk1ham9yLCAkbnVvdmEuTWlub3IsICRudW92YS5CdWlsZAogICRwcmltYSA9IFZlcnNpb25lUmVsICRyZWxGbQogICMgbWFpIGluZGlldHJvOiBjb24gbGEgcmVsZWFzZSBpbnN0YWxsYXRhIG5vdGEgc2kgY29uZnJvbnRhIHR1dHRvOyBzZSBub24gZScgbm90YSwgc29sbyBzZSBSdXN0RGVzayBkZW50cm8gZScgcGl1JyBudW92bwogIGlmICgkcHJpbWEpIHsgaWYgKCRudW92YSAtbGUgJHByaW1hKSB7IFNjcml2aSAicmVsZWFzZSAkcmVsIG5vbiBwaXUnIG51b3ZhIGRpICQoJHJlbEZtKTogbmllbnRlIjsgcmV0dXJuIH0gfQogIGVsc2VpZiAoLW5vdCAkdmVyUkQgLW9yIFt2ZXJzaW9uXSRiYXNlIC1sZSBbdmVyc2lvbl0kdmVyUkQpIHsgU2NyaXZpICJyZWxlYXNlICQoJHJlbCk6IHF1ZWxsYSBpbnN0YWxsYXRhIG5vbiBlJyBub3RhIGUgUnVzdERlc2sgZGVudHJvICgkdmVyUkQpIG5vbiBlJyBwaXUnIHZlY2NoaW86IG5pZW50ZSI7IHJldHVybiB9CiAgdHJ5IHsKICAkY29ubiA9IEAoR2V0LUNpbUluc3RhbmNlIFdpbjMyX1Byb2Nlc3MgLUZpbHRlciAiTmFtZT0nRmFzdG1lZGlhQXNzaXN0ZW56YS5leGUnIiAtRXJyb3JBY3Rpb24gU2lsZW50bHlDb250aW51ZSB8IFdoZXJlLU9iamVjdCB7ICIkKCRfLkNvbW1hbmRMaW5lKSIgLW1hdGNoICctLShjbXxjb25uZWN0fGZpbGUtdHJhbnNmZXJ8cG9ydC1mb3J3YXJkfHJkcHx2aWV3LWNhbWVyYXx0ZXJtaW5hbClcYicgfSkKICBpZiAoJGNvbm4uQ291bnQpIHsgRXNpdG9GbSAncmltYW5kYXRvJyAnY29sbGVnYW1lbnRvIGluIGNvcnNvJzsgcmV0dXJuIH0KICAkYXR0ZXNvID0gIiQoJHJpc3AubWFyY2hpby5zaGEyNTYpIgogIGlmICgkYXR0ZXNvIC1jbm90bWF0Y2ggJ15bMC05YS1mQS1GXXs2NH1ceicpIHsgRXNpdG9GbSAnZXJyb3JlJyAnaW1wcm9udGEgZGkgRmFzdG1lZGlhQXNzaXN0ZW56YS5leGUgbWFuY2FudGUnOyByZXR1cm4gfQogICRhZ2cgPSBKb2luLVBhdGggJGRpciAiYWdnaW9ybmFtZW50byIKICBOZXctSXRlbSAtSXRlbVR5cGUgRGlyZWN0b3J5IC1Gb3JjZSAtUGF0aCAkYWdnIHwgT3V0LU51bGwKICAkZW52OlRFTVAgPSAkYWdnOyAkZW52OlRNUCA9ICRhZ2cgICAjIGNvbWUgcGVyIFJ1c3REZXNrOiBDOlxXaW5kb3dzXFRlbXAgbGEgc2NyaXZvbm8gYW5jaGUgZ2xpIHV0ZW50aQogICRmID0gSm9pbi1QYXRoICRhZ2cgIkZhc3RtZWRpYUFzc2lzdGVuemEtJHJlbC5leGUiCiAgUmVtb3ZlLUl0ZW0gLUxpdGVyYWxQYXRoICRmIC1Gb3JjZSAtRXJyb3JBY3Rpb24gU2lsZW50bHlDb250aW51ZQogIHRyeSB7IEludm9rZS1XZWJSZXF1ZXN0IC1VcmkgImh0dHBzOi8vZ2l0aHViLmNvbS9TaW1vbmVDYWxhbWl0YTIwL2Zhc3RtZWRpYS1jbGllbnQvcmVsZWFzZXMvZG93bmxvYWQvJHJlbC9GYXN0bWVkaWFBc3Npc3RlbnphLmV4ZSIgLU91dEZpbGUgJGYgLVVzZUJhc2ljUGFyc2luZyAtVGltZW91dFNlYyA2MDAgfSBjYXRjaCB7IEVzaXRvRm0gJ2Vycm9yZScgJ2Rvd25sb2FkIG5vbiByaXVzY2l0byc7IHJldHVybiB9CiAgaWYgKChHZXQtRmlsZUhhc2ggLUxpdGVyYWxQYXRoICRmIC1BbGdvcml0aG0gU0hBMjU2KS5IYXNoIC1uZSAkYXR0ZXNvLlRvVXBwZXIoKSkgeyBSZW1vdmUtSXRlbSAtTGl0ZXJhbFBhdGggJGYgLUZvcmNlIC1FcnJvckFjdGlvbiBTaWxlbnRseUNvbnRpbnVlOyBFc2l0b0ZtICdlcnJvcmUnICdpbCBmaWxlIHNjYXJpY2F0byBub24gY29ycmlzcG9uZGUgYWxsIGltcHJvbnRhJzsgcmV0dXJuIH0KICAkb3JtYSA9IHsgdHJ5IHsgJGkgPSBHZXQtSXRlbSAtTGl0ZXJhbFBhdGggJGZtIC1FcnJvckFjdGlvbiBTdG9wOyAiJCgkaS5MYXN0V3JpdGVUaW1lVXRjLlRpY2tzKS8kKCRpLkxlbmd0aCkiIH0gY2F0Y2ggeyAiIiB9IH0KICAkb3JtYVByaW1hID0gJiAkb3JtYQogIFNjcml2aSAiaW5zdGFsbG8gRmFzdG1lZGlhQXNzaXN0ZW56YSAkcmVsIChpbXByb250YSBjb250cm9sbGF0YSkiCiAgIyBjb21lIGlsIGNvbWFuZG86ICItLXNpbGVudC1pbnN0YWxsIiB0aWVuZSBJRCwgY2hpYXZlLCBzZXJ2ZXIgZSBwYXNzd29yZCAoY29uZmlndXJhemlvbmUgZGVsIHNlcnZpemlvKTsgbmllbnRlIC1XYWl0LAogICMgc2kgYXNwZXR0YSBjaGUgbm9uIHJlc3RpIG5lc3N1biBwcm9jZXNzbyAiLS1zaWxlbnQtaW5zdGFsbCIgKGFsIG1hc3NpbW8gMTAgbWludXRpKQogICRwciA9IFN0YXJ0LVByb2Nlc3MgLUZpbGVQYXRoICRmIC1Bcmd1bWVudExpc3QgIi0tc2lsZW50LWluc3RhbGwiIC1QYXNzVGhydQogIGZvciAoJGkgPSAwOyAkaSAtbHQgMzAwOyAkaSsrKSB7CiAgICBTdGFydC1TbGVlcCAtU2Vjb25kcyAyCiAgICBpZiAoLW5vdCAkcHIuSGFzRXhpdGVkKSB7IGNvbnRpbnVlIH0KICAgIGlmICgtbm90IEAoR2V0LUNpbUluc3RhbmNlIFdpbjMyX1Byb2Nlc3MgLUZpbHRlciAiTmFtZSBMSUtFICdGYXN0bWVkaWFBc3Npc3RlbnphJSciIC1FcnJvckFjdGlvbiBTaWxlbnRseUNvbnRpbnVlIHwgV2hlcmUtT2JqZWN0IHsgIiQoJF8uQ29tbWFuZExpbmUpIiAtbWF0Y2ggJy0tc2lsZW50LWluc3RhbGwnIH0pLkNvdW50KSB7IGJyZWFrIH0KICB9CiAgZm9yICgkaSA9IDA7ICRpIC1sdCAzMCAtYW5kIC1ub3QgKChWZXJzaW9uZVJEKSAtZXEgJGJhc2UgLWFuZCAoR2V0LVNlcnZpY2UgLU5hbWUgRmFzdG1lZGlhQXNzaXN0ZW56YSAtRXJyb3JBY3Rpb24gU2lsZW50bHlDb250aW51ZSkpOyAkaSsrKSB7IFN0YXJ0LVNsZWVwIC1TZWNvbmRzIDIgfQogIFN0YXJ0LVNsZWVwIC1TZWNvbmRzIDUKICB0cnkgeyBTdGFydC1TZXJ2aWNlIC1OYW1lIEZhc3RtZWRpYUFzc2lzdGVuemEgLUVycm9yQWN0aW9uIFNpbGVudGx5Q29udGludWUgfSBjYXRjaCB7fQogIFJlbW92ZS1JdGVtIC1MaXRlcmFsUGF0aCAkZiAtRm9yY2UgLUVycm9yQWN0aW9uIFNpbGVudGx5Q29udGludWUKICAkaWQyID0gIiIKICBmb3IgKCRpID0gMDsgJGkgLWx0IDEwIC1hbmQgLW5vdCAkaWQyOyAkaSsrKSB7IHRyeSB7ICRpZDIgPSAoKCYgJGZtIC0tZ2V0LWlkIHwgT3V0LVN0cmluZykuVHJpbSgpKSAtcmVwbGFjZSAnW14wLTldJywgJycgfSBjYXRjaCB7fTsgaWYgKC1ub3QgJGlkMikgeyBTdGFydC1TbGVlcCAtU2Vjb25kcyAzIH0gfQogICRvcm1hRG9wbyA9ICYgJG9ybWEKICBpZiAoKFZlcnNpb25lUkQpIC1lcSAkYmFzZSAtYW5kICRvcm1hRG9wbyAtYW5kICRvcm1hRG9wbyAtbmUgJG9ybWFQcmltYSkgewogICAgIyBpbnN0YWxsYXRvOiBpbCBzZWdubyBzaSByaXNjcml2ZSBkYSB6ZXJvIChtYWkgZGVudHJvIHVuIGZpbGUgY29sbGVnYXRvKSwgc29sbyBpbiB1bmEgY2FydGVsbGEgZGkgU1lTVEVNIG8gQWRtaW5pc3RyYXRvcnMKICAgICRjYXJ0ID0gU3BsaXQtUGF0aCAtUGFyZW50ICRzZWdub1JlbAogICAgaWYgKEZpZGF0YSAkY2FydCkgewogICAgICB0cnkgeyBbSU8uRmlsZV06OkRlbGV0ZSgkc2Vnbm9SZWwpOyBbSU8uRmlsZV06OldyaXRlQWxsVGV4dCgkc2Vnbm9SZWwsICRyZWwpIH0gY2F0Y2ggeyBTY3JpdmkgInNlZ25vIGRlbGxhIHJlbGVhc2Ugbm9uIHNjcml0dG86ICQoJF8uRXhjZXB0aW9uLk1lc3NhZ2UpIiB9CiAgICB9IGVsc2UgeyBTY3JpdmkgInNlZ25vIGRlbGxhIHJlbGVhc2Ugbm9uIHNjcml0dG86IGNhcnRlbGxhICRjYXJ0IG1hbmNhbnRlIG8gbm9uIGRpIHVuIGFtbWluaXN0cmF0b3JlIiB9CiAgICBpZiAoJGlkMiAtYW5kICRpZCAtYW5kICRpZDIgLW5lICRpZCkgeyBFc2l0b0ZtICdlcnJvcmUnICJhZ2dpb3JuYXRvIG1hIGwnSUQgZScgY2FtYmlhdG8gKCRpZCAtPiAkaWQyKSIgfQogICAgZWxzZWlmICgtbm90ICRpZDIpIHsgRXNpdG9GbSAnZXJyb3JlJyAiYWdnaW9ybmF0byBtYSBsJ0lEIG5vbiBzaSBsZWdnZSIgfQogICAgZWxzZSB7IEVzaXRvRm0gJ29rJyAiZGEgJChpZiAoJHJlbEZtKSB7ICRyZWxGbSB9IGVsc2UgeyAkdmVyUkQgfSkiIH0KICB9IGVsc2UgeyBFc2l0b0ZtICdlcnJvcmUnICJpbnN0YWxsYXppb25lIG5vbiByaXVzY2l0YSAodmVyc2lvbmUgJChWZXJzaW9uZVJEKSwgZmlsZSAkKGlmICgkb3JtYURvcG8gLW5lICRvcm1hUHJpbWEpIHsgJ2NhbWJpYXRvJyB9IGVsc2UgeyAnbm9uIGNhbWJpYXRvJyB9KSkiIH0KICB9IGNhdGNoIHsgRXNpdG9GbSAnZXJyb3JlJyAiZXJyb3JlIGltcHJldmlzdG86ICQoJF8uRXhjZXB0aW9uLk1lc3NhZ2UpIiB9CiAgcmV0dXJuCn0KaWYgKC1ub3QgJHYpIHsgU2NyaXZpICJkYXRpIG1hbmRhdGkgKFJ1c3REZXNrICR2ZXJSRCkiOyByZXR1cm4gfQpmdW5jdGlvbiBFc2l0bygkc3RhdG8sICRkZXQpIHsKICBTY3JpdmkgImFnZ2lvcm5hbWVudG8gYSAkKCR2KTogJHN0YXRvICRkZXQiCiAgdHJ5IHsgTWFuZGEgQHsgc2VkZSA9ICRzZWRlOyBnaXJvID0gJGdpcm9WZXI7IGlkID0gJGlkOyBzZWdyZXRvID0gJHNlZzsgc2lzdGVtYSA9ICd3aW5kb3dzJzsgdmVyc2lvbmUgPSAoVmVyc2lvbmVSRCk7IGVzaXRvID0gQHsgc3RhdG8gPSAkc3RhdG87IHZlcnNpb25lID0gJHY7IGRldHRhZ2xpbyA9ICIkZGV0IiB9IH0gfCBPdXQtTnVsbCB9IGNhdGNoIHt9Cn0KIyBzb2xvIGNpZnJlIEFTQ0lJIGUgbmllbnRlIGEgY2FwbyBpbiBmb25kbyAoaW4gLk5FVCBcZCBhY2NldHRhIGFuY2hlIGFsdHJlIGNpZnJlIGUgJCBhY2NldHRhIHVuIGEgY2FwbyBmaW5hbGUpCmlmICgkdiAtY25vdG1hdGNoICdeWzAtOV17MSwzfVwuWzAtOV17MSwzfVwuWzAtOV17MSwzfVx6JykgeyAkdiA9ICIiOyBFc2l0byAnZXJyb3JlJyAndmVyc2lvbmUgbm9uIHZhbGlkYSc7IHJldHVybiB9CmlmICgtbm90ICR2ZXJSRCkgeyBFc2l0byAnZXJyb3JlJyAndmVyc2lvbmUgaW5zdGFsbGF0YSBub24gbGV0dGEnOyByZXR1cm4gfQppZiAoW3ZlcnNpb25dJHYgLWxlIFt2ZXJzaW9uXSR2ZXJSRCkgeyBTY3JpdmkgInZlcnNpb25lICR2IG5vbiBwaXUnIG51b3ZhIGRpICQoJHZlclJEKTogbmllbnRlIjsgcmV0dXJuIH0KdHJ5IHsKJGNvbm4gPSBAKEdldC1DaW1JbnN0YW5jZSBXaW4zMl9Qcm9jZXNzIC1GaWx0ZXIgIk5hbWU9J3J1c3RkZXNrLmV4ZSciIC1FcnJvckFjdGlvbiBTaWxlbnRseUNvbnRpbnVlIHwgV2hlcmUtT2JqZWN0IHsgIiQoJF8uQ29tbWFuZExpbmUpIiAtbWF0Y2ggJy0tKGNtfGNvbm5lY3R8ZmlsZS10cmFuc2Zlcnxwb3J0LWZvcndhcmR8cmRwfHZpZXctY2FtZXJhfHRlcm1pbmFsKVxiJyB9KQppZiAoJGNvbm4uQ291bnQpIHsgRXNpdG8gJ3JpbWFuZGF0bycgJ2NvbGxlZ2FtZW50byBpbiBjb3Jzbyc7IHJldHVybiB9CiRub21lID0gJChpZiAoJG1zaSkgeyAicnVzdGRlc2stJHYteDg2XzY0Lm1zaSIgfSBlbHNlIHsgInJ1c3RkZXNrLSR2LXg4Nl82NC5leGUiIH0pCiRhdHRlc28gPSAiJCgkcmlzcC5pbXByb250ZS4kbm9tZSkiCmlmICgkYXR0ZXNvIC1ub3RtYXRjaCAnXlswLTlhLWZBLUZdezY0fSQnKSB7IEVzaXRvICdlcnJvcmUnICJpbXByb250YSBkaSAkbm9tZSBtYW5jYW50ZSI7IHJldHVybiB9CiRhZ2cgPSBKb2luLVBhdGggJGRpciAiYWdnaW9ybmFtZW50byIKTmV3LUl0ZW0gLUl0ZW1UeXBlIERpcmVjdG9yeSAtRm9yY2UgLVBhdGggJGFnZyB8IE91dC1OdWxsCiRlbnY6VEVNUCA9ICRhZ2c7ICRlbnY6VE1QID0gJGFnZyAgICMgbGF2b3JvIDY4LCBwcmVjYXV6aW9uZTogQzpcV2luZG93c1xUZW1wIGxhIHNjcml2b25vIGFuY2hlIGdsaSB1dGVudGkKJGYgPSBKb2luLVBhdGggJGFnZyAkbm9tZQpSZW1vdmUtSXRlbSAtTGl0ZXJhbFBhdGggJGYgLUZvcmNlIC1FcnJvckFjdGlvbiBTaWxlbnRseUNvbnRpbnVlCnRyeSB7IEludm9rZS1XZWJSZXF1ZXN0IC1VcmkgImh0dHBzOi8vZ2l0aHViLmNvbS9ydXN0ZGVzay9ydXN0ZGVzay9yZWxlYXNlcy9kb3dubG9hZC8kdi8kbm9tZSIgLU91dEZpbGUgJGYgLVVzZUJhc2ljUGFyc2luZyAtVGltZW91dFNlYyA2MDAgfSBjYXRjaCB7IEVzaXRvICdlcnJvcmUnICdkb3dubG9hZCBub24gcml1c2NpdG8nOyByZXR1cm4gfQppZiAoKEdldC1GaWxlSGFzaCAtTGl0ZXJhbFBhdGggJGYgLUFsZ29yaXRobSBTSEEyNTYpLkhhc2ggLW5lICRhdHRlc28uVG9VcHBlcigpKSB7IFJlbW92ZS1JdGVtIC1MaXRlcmFsUGF0aCAkZiAtRm9yY2UgLUVycm9yQWN0aW9uIFNpbGVudGx5Q29udGludWU7IEVzaXRvICdlcnJvcmUnICdpbCBmaWxlIHNjYXJpY2F0byBub24gY29ycmlzcG9uZGUgYWxsIGltcHJvbnRhJzsgcmV0dXJuIH0KJGZpcm1hID0gR2V0LUF1dGhlbnRpY29kZVNpZ25hdHVyZSAtTGl0ZXJhbFBhdGggJGYKaWYgKCRmaXJtYS5TdGF0dXMgLW5lICdWYWxpZCcpIHsgUmVtb3ZlLUl0ZW0gLUxpdGVyYWxQYXRoICRmIC1Gb3JjZSAtRXJyb3JBY3Rpb24gU2lsZW50bHlDb250aW51ZTsgRXNpdG8gJ2Vycm9yZScgImZpcm1hIGRpIFdpbmRvd3Mgbm9uIHZhbGlkYSAoJCgkZmlybWEuU3RhdHVzKSkiOyByZXR1cm4gfQpTY3JpdmkgImluc3RhbGxvICRub21lIChmaXJtYXRvIGRhICQoJGZpcm1hLlNpZ25lckNlcnRpZmljYXRlLlN1YmplY3QpKSIKJGNvZGljZSA9ICIiCnRyeSB7CiAgaWYgKCRtc2kpIHsgJHByID0gU3RhcnQtUHJvY2VzcyAtRmlsZVBhdGggbXNpZXhlYy5leGUgLUFyZ3VtZW50TGlzdCAiL2kgYCIkZmAiIC9xbiAvbm9yZXN0YXJ0IiAtV2FpdCAtUGFzc1RocnU7ICRjb2RpY2UgPSAkcHIuRXhpdENvZGUgfQogIGVsc2UgeyAgICMgbmllbnRlIC1XYWl0OiBhc3BldHRlcmViYmUgYW5jaGUgaWwgUnVzdERlc2sgIi0tdHJheSIgY2hlIGwnYWdnaW9ybmFtZW50byByaWFwcmUgKHJlc3RlcmViYmUgZmVybW8gcGVyIHNlbXByZSkKICAgICMgaWwgZmlsZSBzY2FyaWNhdG8gYXByZSB1biBzZWNvbmRvIHJ1c3RkZXNrLmV4ZSBjb24gIi0tdXBkYXRlIiBlZCBlc2NlIHN1Yml0bzogc2kgYXNwZXR0YSBjaGUgbm9uIG5lIHJlc3RpIG5lc3N1bm8KICAgICRwciA9IFN0YXJ0LVByb2Nlc3MgLUZpbGVQYXRoICRmIC1Bcmd1bWVudExpc3QgIi0tdXBkYXRlIiAtUGFzc1RocnUKICAgIGlmICgkcHIuV2FpdEZvckV4aXQoNjAwMDAwKSkgeyAkY29kaWNlID0gJHByLkV4aXRDb2RlIH0gZWxzZSB7ICRjb2RpY2UgPSAnbm9uIGZpbml0byBpbiAxMCBtaW51dGknIH0KICAgIGZvciAoJGkgPSAwOyAkaSAtbHQgMTUwOyAkaSsrKSB7CiAgICAgIGlmICgtbm90IEAoR2V0LUNpbUluc3RhbmNlIFdpbjMyX1Byb2Nlc3MgLUZpbHRlciAiTmFtZSBMSUtFICdydXN0ZGVzayUnIiAtRXJyb3JBY3Rpb24gU2lsZW50bHlDb250aW51ZSB8IFdoZXJlLU9iamVjdCB7ICIkKCRfLkNvbW1hbmRMaW5lKSIgLW1hdGNoICdccy0tdXBkYXRlXGInIH0pLkNvdW50KSB7IGJyZWFrIH0KICAgICAgU3RhcnQtU2xlZXAgLVNlY29uZHMgMgogICAgfQogIH0KfSBjYXRjaCB7ICRjb2RpY2UgPSAkXy5FeGNlcHRpb24uTWVzc2FnZSB9CmZvciAoJGkgPSAwOyAkaSAtbHQgOTAgLWFuZCAoVmVyc2lvbmVSRCkgLW5lICR2OyAkaSsrKSB7IFN0YXJ0LVNsZWVwIC1TZWNvbmRzIDIgfQpTdGFydC1TbGVlcCAtU2Vjb25kcyA1CnRyeSB7IFN0YXJ0LVNlcnZpY2UgLU5hbWUgUnVzdERlc2sgLUVycm9yQWN0aW9uIFNpbGVudGx5Q29udGludWUgfSBjYXRjaCB7fQpSZW1vdmUtSXRlbSAtTGl0ZXJhbFBhdGggJGYgLUZvcmNlIC1FcnJvckFjdGlvbiBTaWxlbnRseUNvbnRpbnVlCiRpZDIgPSAiIgpmb3IgKCRpID0gMDsgJGkgLWx0IDEwIC1hbmQgLW5vdCAkaWQyOyAkaSsrKSB7IHRyeSB7ICRpZDIgPSAoKCYgJGV4ZSAtLWdldC1pZCB8IE91dC1TdHJpbmcpLlRyaW0oKSkgLXJlcGxhY2UgJ1teMC05XScsICcnIH0gY2F0Y2gge307IGlmICgtbm90ICRpZDIpIHsgU3RhcnQtU2xlZXAgLVNlY29uZHMgMyB9IH0KaWYgKChWZXJzaW9uZVJEKSAtZXEgJHYpIHsKICBpZiAoJGlkMiAtYW5kICRpZCAtYW5kICRpZDIgLW5lICRpZCkgeyBFc2l0byAnZXJyb3JlJyAiYWdnaW9ybmF0byBtYSBsJ0lEIGUnIGNhbWJpYXRvICgkaWQgLT4gJGlkMikiIH0gZWxzZSB7IEVzaXRvICdvaycgImRhICR2ZXJSRCIgfQp9IGVsc2UgeyBFc2l0byAnZXJyb3JlJyAiaW5zdGFsbGF6aW9uZSBub24gcml1c2NpdGEgKGNvZGljZSAkY29kaWNlKSIgfQp9IGNhdGNoIHsgRXNpdG8gJ2Vycm9yZScgImVycm9yZSBpbXByZXZpc3RvOiAkKCRfLkV4Y2VwdGlvbi5NZXNzYWdlKSIgfQo=')), (New-Object Text.UTF8Encoding $true))
    [IO.File]::WriteAllText((Join-Path $gDir "pc-id.txt"), "$id")
    $tAz = New-ScheduledTaskAction -Execute "powershell.exe" -Argument "-NoProfile -NonInteractive -ExecutionPolicy Bypass -File `"$gFile`""
    # lavoro 84 (Decisione 96): ogni 6 ore (inizio a caso nelle prossime 6 ore) e 15 minuti dopo l'avvio
    $tGiorno = New-ScheduledTaskTrigger -Once -At ((Get-Date).AddMinutes((Get-Random -Minimum 5 -Maximum 360))) -RepetitionInterval (New-TimeSpan -Hours 6) -RandomDelay (New-TimeSpan -Minutes 30)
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
    Fm-Esito "ID $id gia' registrato da un altro computer: va sbloccato in console"
  } else {
    Write-Host "Programma installato (ID $id), ma la console non ha ricevuto la password: rilancia il comando." -ForegroundColor Yellow
    Write-Host "Dettaglio per Fastmedia: $($_.Exception.Message) $($_.ErrorDetails.Message)" -ForegroundColor DarkGray
    Fm-Esito "programma installato (ID $id) ma la console non ha ricevuto la password: $($_.Exception.Message)"
  }
}
# Simone, 11 e 12/12/2026: un solo collegamento «Assistenza Fastmedia» sul desktop e uno nel menu Start, al posto di quelli dei
# programmi (cambia solo quello che si vede dove si clicca) e, per i clienti, «Fastmedia Hub».
try {
  $fmIco = "$fmStato\fastmedia.ico"
  if (-not (Test-Path -LiteralPath $fmIco)) { try { Invoke-WebRequest -UseBasicParsing -Uri 'http://localhost:8800/static/fastmedia.ico' -OutFile $fmIco -TimeoutSec 20; Fm-Icona } catch {} }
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
} catch { Write-Host "collegamenti Fastmedia non creati: $($_.Exception.Message)" }
# a fine installazione apre la finestra di RustDesk (Simone, 09/12/2026). Tramite explorer.exe parte come l'utente
# davanti al PC, non come amministratore; mai da SYSTEM o senza finestra (GPO, attivita' pianificata)
try {
  if ([Environment]::UserInteractive -and -not [Security.Principal.WindowsIdentity]::GetCurrent().IsSystem -and (Test-Path $exe)) {
    Start-Process -FilePath "$env:windir\explorer.exe" -ArgumentList ('"' + $exe + '"')
  }
} catch {}
} finally { Fm-Fine }
