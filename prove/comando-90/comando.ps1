# Fastmedia Assistenza Remota - installa il programma e attiva l'accesso diretto dei tecnici.
# Sede: Sede Prova 90. Lanciare in PowerShell come Amministratore.
$ErrorActionPreference = "Stop"
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
$ProgressPreference = "SilentlyContinue"   # in PowerShell 5.1 la barra di avanzamento rende il download lentissimo
$fmSystem = [Security.Principal.WindowsIdentity]::GetCurrent().IsSystem
# lavoro 89 (lavoro 90: anche nell'MSI per server): il programma si lancia solo se c'e' ancora (l'antivirus puo' toglierlo in qualsiasi momento) e un suo errore non ferma lo script
function Fm-Lancia($f, [string[]]$a) { if (-not (Test-Path -LiteralPath $f)) { return "" }; try { return ((& $f @a | Out-String).Trim()) } catch { return "" } }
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
function Fm-Esito($m) { try { $j = @{ code = 'CODICEprova90abcdefgh'; hostname = $env:COMPUTERNAME; motivo = "$m"; da = 'comando' } | ConvertTo-Json -Compress; Invoke-RestMethod -UseBasicParsing -Method Post -Uri 'http://localhost:8800/api/pc/esito' -ContentType 'application/json; charset=utf-8' -Body ([Text.Encoding]::UTF8.GetBytes($j)) -TimeoutSec 15 | Out-Null } catch {} }
function Fm-Errore($m) { Write-Host "$m" -ForegroundColor Red; Fm-Esito $m }
if ([Environment]::OSVersion.Version -lt [version]'10.0') { Fm-Errore "Windows troppo vecchio per il programma di assistenza: serve Windows 10 o 11. Non installo niente."; return }
$cfg = '=0nI9s0SLt0SLt0SLt0SLt0SLt0SLt0SLt0SLt0SLt0SLt0SLt0SLt0SLt0SLtkI6ISeltmIsICZpxWY25WauEmdvJHcuATOlRWZz9yL6MHc0RHaiojIpBXYiwiIklGbhZnbp5SY29mcw5CM5UGZlNnI6ISehxWZyJCLiQWasFmdulmLhZ3byBnLwkTZkV2ciojI0N3boJye'
# Decisione 55: un PC gia' collegato a un ALTRO server RustDesk (es. il server dedicato di un cliente) non si sposta.
# Si guarda la chiave del server nella configurazione di RustDesk (solo se RustDesk e' installato; lavoro 59: anche FastmediaAssistenza). Va bene: la chiave di
# questa sede; per un server dedicato anche quella della sede Fastmedia (passaggio al server del cliente, lavoro 45);
# lo stesso indirizzo di questa sede (sede reinstallata con chiavi nuove).
$chiaviOk = @('KKKKKKKKKKKKKKKKKKKKKKKKKKKKKKKKKKKKKKKKKKK=')
# chiavi dei server nostri eliminati dalla console (Decisione 58): il PC si sposta, ma non conta come «gia' nostro»
# (la domanda alla console della Decisione 56 si fa lo stesso)
$chiaviTolte = @()
$hostSede = 'sede90.prova.invalid'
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
$controllaConsole = ($false -and ('CODICEprova90abcdefgh' -ne ''))
if ($altro) {
  $motivo = "Questo PC e' gia' collegato a un altro server RustDesk ($altro): non lo sposto. Usa il comando dell'accesso diretto (o l'MSI) di quel server, dalla sua pagina in console. Se era un nostro server eliminato: in console, Server dedicati, premi 'Era un nostro server' e rilancia."
  # Simone 10/12/2026: lo si segnala alla console (admin: «Era un nostro server: sposta i suoi PC»)
  if ('CODICEprova90abcdefgh' -ne '') {
    try {
      $corpo = @{ code = 'CODICEprova90abcdefgh'; hostname = $env:COMPUTERNAME; key = $altroKey; host = $altroHost } | ConvertTo-Json -Compress
      Invoke-RestMethod -UseBasicParsing -Uri 'http://localhost:8800/api/pc/server-sconosciuto' -Method Post -ContentType 'application/json' -Body $corpo -TimeoutSec 15 | Out-Null
    } catch {}
  }
} elseif ($fmDubbio) {
  # lavoro 72 (Decisione 55): nel dubbio il PC non si sposta. Niente segnalazione alla console: la chiave letta non e' sicura
  $motivo = "In un profilo utente di questo PC c'e' una configurazione di RustDesk che potrebbe indicare un altro server, ma non riesco a capire se e' davvero di quell'utente: nel dubbio non sposto il PC. Avvisa Fastmedia: si controlla a mano."
} elseif ($controllaConsole -and -not $giaNostro) {
  # Decisione 56: prima di installare, la console dice se il PC (per nome) e' di un cliente con un server dedicato
  # 11/12/2026: tre tentativi (all'avvio del PC, con GPO o Intune, la rete puo' non essere ancora pronta)
  $corpo = @{ code = 'CODICEprova90abcdefgh'; hostname = $env:COMPUTERNAME } | ConvertTo-Json -Compress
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
$marchioRel = 'v1.5.5-fm4'; $marchioSha = '9FB20853E0D94FA4E8A1D714A7BF9BE7626A8D690BBE94159716D5F42FA78048'   # vuoti: interruttore spento in console
# lavoro 90: l'MSI di riserva che lancia il comando e' gia' passato a RustDesk ufficiale (FastmediaAssistenza tolto dall'antivirus):
# il comando non riprova FastmediaAssistenza (lo mette l'MSI, nel blocco a parte da cui si lancia il comando)
if ($fmSoloUfficiale) { $marchioRel = ''; $marchioSha = '' }
$soloUfficiale = $false   # MSI dei tecnici: sempre il RustDesk ufficiale, FastmediaAssistenza non si tocca
$conMarchio = (-not $soloUfficiale) -and (($marchioRel -ne '') -or (Test-Path -LiteralPath $fmExe))
$togliUfficiale = $false; $migra = $false; $idVecchio = ""; $fmCreati = New-Object System.Collections.ArrayList
# lavoro 89: $fmPrima = FastmediaAssistenza c'era gia' (non si toglie mai); $fmPerche = perche' FastmediaAssistenza non si puo'
# usare (il comando passa a RustDesk ufficiale); $rdSpento = RustDesk spento da qui (alla fine, se non gira niente, si riaccende)
$fmPrima = Test-Path -LiteralPath $fmExe; $fmPerche = ""; $rdSpento = $false
$fmRipiego = $true   # se FastmediaAssistenza non va si continua con RustDesk ufficiale (MSI dei tecnici: ci si ferma come prima)
# lavoro 90 (Decisione 99): passando a FastmediaAssistenza RustDesk non si disinstalla piu': resta installato, fermo e disattivato
# (servizio Disabled, processi chiusi, niente avvio automatico del vassoio). Il segno (cartella chiusa, data UTC e ID, scritto una
# volta sola) lo legge il controllo giornaliero: dal giorno dopo toglie RustDesk se FastmediaAssistenza funziona, se no lo riaccende
$segnoFermo = Join-Path $env:ProgramData "Fastmedia\rustdesk-fermo.txt"
$rdVassoio = Join-Path $env:ProgramData "Microsoft\Windows\Start Menu\Programs\Startup\RustDesk Tray.lnk"
function Fm-Parcheggia {
  Stop-Service -Name RustDesk -Force -ErrorAction SilentlyContinue
  try { Set-Service -Name RustDesk -StartupType Disabled -ErrorAction Stop } catch {}
  Get-Process -Name rustdesk -ErrorAction SilentlyContinue | Stop-Process -Force -ErrorAction SilentlyContinue
  # RustDesk 1.5.5 si avvia con Windows col collegamento «RustDesk Tray» in Esecuzione automatica (provato su Windows, lavoro 90)
  try { if ((Test-Path -LiteralPath $rdVassoio -PathType Leaf) -and ((New-Object -ComObject WScript.Shell).CreateShortcut($rdVassoio).TargetPath -eq $rdExe)) { Remove-Item -LiteralPath $rdVassoio -Force -ErrorAction SilentlyContinue } } catch {}
  # il segno si scrive una volta sola: rilanciando il comando la data resta quella del primo passaggio (se no RustDesk non si toglierebbe mai)
  try {
    $fmD = Split-Path -Parent $segnoFermo
    if ((Test-Path -LiteralPath $fmD -PathType Container) -and -not (Fm-Collegamento $fmD) -and -not ((Test-Path -LiteralPath $segnoFermo) -and -not (Fm-Collegamento $segnoFermo) -and ((Get-Content -LiteralPath $segnoFermo -Raw) -match '^\d{4}-\d\d-\d\dT\d\d:\d\d:\d\dZ'))) {
      [IO.File]::Delete($segnoFermo); [IO.File]::WriteAllText($segnoFermo, "$((Get-Date).ToUniversalTime().ToString('yyyy-MM-ddTHH:mm:ssZ')) $idVecchio")
    }
  } catch {}
}
function Fm-Riaccendi {
  # RustDesk automatico e avviato, col vassoio all'avvio di Windows; via il segno del passaggio
  if (-not (Get-Service -Name RustDesk -ErrorAction SilentlyContinue)) { return }
  try { Set-Service -Name RustDesk -StartupType Automatic -ErrorAction Stop } catch {}
  Start-Service -Name RustDesk -ErrorAction SilentlyContinue
  try {
    if ((Test-Path -LiteralPath $rdExe) -and (Test-Path -LiteralPath (Split-Path -Parent $rdVassoio) -PathType Container) -and -not (Test-Path -LiteralPath $rdVassoio)) {
      $fmV = (New-Object -ComObject WScript.Shell).CreateShortcut($rdVassoio); $fmV.TargetPath = $rdExe; $fmV.Arguments = "--tray"; $fmV.WorkingDirectory = (Split-Path -Parent $rdExe); $fmV.Save()
    }
  } catch {}
  Remove-Item -LiteralPath $segnoFermo -Force -ErrorAction SilentlyContinue
}
# lavoro 90: RustDesk gia' fermo apposta (PC passato prima) e FastmediaAssistenza che c'e' e gira: RustDesk non si riaccende e non
# si guarda il suo ID (resta fermo fino al controllo giornaliero; mai due programmi accesi con lo stesso ID)
$rdParcheggiato = $false
if (-not $soloUfficiale -and $fmPrima -and "$((Get-Service -Name RustDesk -ErrorAction SilentlyContinue).StartType)" -eq 'Disabled') {
  $fmS = Get-Service -Name FastmediaAssistenza -ErrorAction SilentlyContinue
  if ($fmS -and "$($fmS.Status)" -ne 'Running') { Start-Service -Name FastmediaAssistenza -ErrorAction SilentlyContinue; for ($i = 0; $i -lt 10 -and "$((Get-Service -Name FastmediaAssistenza -ErrorAction SilentlyContinue).Status)" -ne 'Running'; $i++) { Start-Sleep -Seconds 2 } }
  $rdParcheggiato = "$((Get-Service -Name FastmediaAssistenza -ErrorAction SilentlyContinue).Status)" -eq 'Running'
  if ($rdParcheggiato) { Write-Host "RustDesk resta fermo e disattivato: c'e' FastmediaAssistenza al suo posto (lo toglie il controllo giornaliero)" }
}
$rdSpento = $rdParcheggiato   # se in questo giro FastmediaAssistenza smette di funzionare, alla fine RustDesk si riaccende
if (-not $soloUfficiale -and -not $fmPrima) {
  # lavoro 89: resti di un comando di prima fermato a meta' (FastmediaAssistenza tolto dall'antivirus, 17/12/2026): il servizio
  # di FastmediaAssistenza senza programma si toglie, e RustDesk lasciato spento e disattivato si riaccende prima di leggerne l'ID
  if (Get-Service -Name FastmediaAssistenza -ErrorAction SilentlyContinue) {
    Write-Host "Tolgo il servizio di FastmediaAssistenza rimasto senza programma"
    Stop-Service -Name FastmediaAssistenza -Force -ErrorAction SilentlyContinue
    try { & "$env:windir\System32\sc.exe" delete FastmediaAssistenza | Out-Null } catch {}
  }
  $rdS = Get-Service -Name RustDesk -ErrorAction SilentlyContinue
  if ($rdS -and (Test-Path -LiteralPath $rdExe) -and "$($rdS.StartType)" -eq 'Disabled') {
    Write-Host "RustDesk era spento e disattivato e FastmediaAssistenza non c'e': lo riaccendo"
    Fm-Riaccendi; Start-Sleep -Seconds 3
  }
}
if ($conMarchio -and (Test-Path -LiteralPath $rdExe) -and -not $rdParcheggiato) {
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
function Fm-TogliMesso {
  # via FastmediaAssistenza messo adesso (mai uno che c'era gia') e la configurazione copiata. Lavoro 89: anche se l'antivirus ha
  # gia' tolto il programma, quando «--uninstall» non si puo' lanciare: servizio, cartella e voce in «App installate» a mano
  if ($fmPrima) { return }
  if (Test-Path -LiteralPath $fmExe) { try { $q = Start-Process -FilePath $fmExe -ArgumentList "--uninstall" -PassThru; $null = $q.WaitForExit(120000) } catch {} }
  Stop-Service -Name FastmediaAssistenza -Force -ErrorAction SilentlyContinue
  Get-Process -Name FastmediaAssistenza -ErrorAction SilentlyContinue | Stop-Process -Force -ErrorAction SilentlyContinue
  if (Get-Service -Name FastmediaAssistenza -ErrorAction SilentlyContinue) { try { & "$env:windir\System32\sc.exe" delete FastmediaAssistenza | Out-Null } catch {} }
  $fmDir = Split-Path -Parent $fmExe
  if ((Test-Path -LiteralPath $fmDir) -and -not ((Get-Item -LiteralPath $fmDir -Force).Attributes -band [IO.FileAttributes]::ReparsePoint)) { Remove-Item -LiteralPath $fmDir -Recurse -Force -ErrorAction SilentlyContinue }
  Remove-Item -LiteralPath 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\FastmediaAssistenza' -Recurse -Force -ErrorAction SilentlyContinue
  foreach ($d in @($fmCreati)) { Remove-Item -LiteralPath $d -Recurse -Force -ErrorAction SilentlyContinue }
  Remove-Item -LiteralPath (Join-Path $env:ProgramData "Fastmedia\programma-release.txt") -Force -ErrorAction SilentlyContinue
}
function Rimetti-Ufficiale {
  # qualcosa non e' andato: via FastmediaAssistenza appena messo (solo se messo adesso), RustDesk come prima (lavoro 90: anche il
  # vassoio all'avvio, via il segno del passaggio)
  Fm-TogliMesso
  Fm-Riaccendi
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
      $rdSpento = $true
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
      # lavoro 89: nel comando non ci si ferma, si passa a RustDesk ufficiale (piu' sotto)
      if ($fmRipiego) { $fmPerche = "installazione non riuscita, il programma non c'e' (tolto dall'antivirus?)" } else {
      if ($migra) { Rimetti-Ufficiale }
      Fm-Errore "Installazione di FastmediaAssistenza non riuscita$(if ($migra) { ': RustDesk resta com''era' })."
      return
      }
    }
    } catch {
      if ($fmRipiego) { $fmPerche = "installazione non riuscita ($($_.Exception.Message))" } else {
      if ($migra) { Rimetti-Ufficiale }
      Fm-Errore "Installazione di FastmediaAssistenza non riuscita ($($_.Exception.Message))$(if ($migra) { ': RustDesk resta com''era' })."
      return
      }
    }
    if (-not $fmPerche) {
    New-Item -ItemType Directory -Force -Path (Split-Path -Parent $segnoRel) | Out-Null
    # lavoro 72: il segno si riscrive sempre da zero (via il nome vecchio, poi un file nuovo): mai dentro un file collegato
    [IO.File]::Delete($segnoRel); [IO.File]::WriteAllText($segnoRel, $marchioRel)
    }
  }
  if ($togliUfficiale -and -not $migra -and -not $fmPerche) {
    # FastmediaAssistenza c'e' gia' e c'e' anche RustDesk: RustDesk fermo subito (stesso ID), tolto alla fine
    $rdSpento = $true
    Stop-Service -Name RustDesk -Force -ErrorAction SilentlyContinue
    try { Set-Service -Name RustDesk -StartupType Disabled -ErrorAction Stop } catch {}
    Get-Process -Name rustdesk -ErrorAction SilentlyContinue | Stop-Process -Force -ErrorAction SilentlyContinue
  }
}
# lavoro 89 (Simone, 17/12/2026): se FastmediaAssistenza non si puo' usare (programma sparito o tolto dall'antivirus, password
# non salvata, programma che non risponde) il comando non si ferma: toglie quello che ha messo adesso, rimette RustDesk ufficiale
# (riacceso con il suo ID, o installato come senza logo) e rifa' da qui il giro con RustDesk: server, password, registrazione
$fmMotivo = ""
:fmGiro for ($fmG = 0; $fmG -lt 2; $fmG++) {
if ($conMarchio -and $fmPerche) {
  if ($fmPrima -and (Test-Path -LiteralPath $fmExe)) {
    # FastmediaAssistenza c'era gia' prima del comando e c'e' ancora: mai RustDesk accanto (stesso ID). Come prima ci si ferma
    if ($togliUfficiale) { Rimetti-Ufficiale }
    Fm-Errore "FastmediaAssistenza: $fmPerche. Riprova il comando tra qualche minuto o avvisa Fastmedia."
    return
  }
  if ($fmPerche.Length -gt 110) { $fmPerche = $fmPerche.Substring(0, 110) + "..." }
  # la console tiene 300 caratteri: prima la parte fissa, poi il motivo
  $fmMotivo = "Installato RustDesk ufficiale al posto di FastmediaAssistenza, probabilmente tolto dall'antivirus: aggiungere la regola Kaspersky (docs/kaspersky.md) e rilanciare il comando. Motivo: $fmPerche"
  Write-Host ""; Write-Host "$fmMotivo" -ForegroundColor Yellow
  Fm-Esito $fmMotivo
  Rimetti-Ufficiale   # via FastmediaAssistenza messo adesso; RustDesk (se c'e') automatico e avviato
  $conMarchio = $false; $togliUfficiale = $false; $migra = $false
  $app = "RustDesk"; $exe = $rdExe; $proc = "rustdesk"; $svcName = $app
  if ($work) { Remove-Item -LiteralPath $work -Recurse -Force -ErrorAction SilentlyContinue; $work = "" }
}
try {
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
if ($conMarchio -and -not (Test-Path -LiteralPath $exe)) { $fmPerche = "il programma e' sparito subito dopo l'installazione"; continue fmGiro }
if (-not (Get-Service -Name $svcName -ErrorAction SilentlyContinue) -and (Test-Path -LiteralPath $exe)) {
  Write-Host "$app c'e' ma manca il suo servizio di Windows: lo creo."
  try {
    New-Service -Name $svcName -BinaryPathName "`"$exe`" --service" -DisplayName "$app Service" -StartupType Automatic | Out-Null
    Start-Service -Name $svcName
  } catch { Write-Host "Servizio non creato: $($_.Exception.Message)" -ForegroundColor Yellow }
}
if (-not $conMarchio) {
  # lavoro 89: RustDesk e' il programma da usare: se il suo servizio e' disattivato (anche da un comando di prima fermato a meta') si riattiva
  $rdS = Get-Service -Name RustDesk -ErrorAction SilentlyContinue
  if ($rdS -and "$($rdS.StartType)" -eq 'Disabled') {
    Write-Host "Il servizio di RustDesk era disattivato: lo riattivo."
    try { Set-Service -Name RustDesk -StartupType Automatic -ErrorAction Stop; Start-Service -Name RustDesk -ErrorAction SilentlyContinue } catch {}
  }
} else {
  # lavoro 90: FastmediaAssistenza fermato dal controllo del PC (non partiva, si era passati a RustDesk): rilanciando il comando si riprova
  $fmS = Get-Service -Name FastmediaAssistenza -ErrorAction SilentlyContinue
  if ($fmS -and "$($fmS.StartType)" -eq 'Disabled') { try { Set-Service -Name FastmediaAssistenza -StartupType Automatic -ErrorAction Stop; Start-Service -Name FastmediaAssistenza -ErrorAction SilentlyContinue } catch {} }
}
if (-not (Get-Service -Name $svcName -ErrorAction SilentlyContinue)) {
  if ($conMarchio) { $fmPerche = "manca il suo servizio di Windows"; continue fmGiro }
  Fm-Errore "Il servizio di Windows di $app non c'e' e non riesco a crearlo: senza il servizio l'accesso diretto non funziona. Disinstalla $app da Impostazioni, App, e rilancia il comando, oppure avvisa Fastmedia."
  if ($togliUfficiale) { Rimetti-Ufficiale }   # lavoro 59: RustDesk non resta fermo e disattivato
  return
}
$nuovoId = $false
if ($nuovoId) {
  # PC clonato: togliamo l'ID copiato e ne scriviamo uno nuovo a caso (quello calcolato dal MAC potrebbe ripetersi)
  $old = (Fm-Lancia $exe '--get-id') -replace '[^0-9]', ''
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
if ($conMarchio -and -not (Test-Path -LiteralPath $exe)) { $fmPerche = "il programma e' sparito subito dopo l'installazione"; continue fmGiro }
Write-Host "Collego il programma al server della sede..."
$null = Fm-Lancia $exe '--config', $cfg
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
  if (-not (Test-Path -LiteralPath $exe)) { $pwOut = "programma sparito"; break }   # lavoro 89: tolto (antivirus?) mentre si aspettava
  $pwOut = Fm-Lancia $exe '--password', $accessPw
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
  if ($conMarchio) { $fmPerche = $(if (Test-Path -LiteralPath $exe) { "non ha salvato la password: $pwOut" } else { "il programma e' sparito subito dopo l'installazione" }); continue fmGiro }
  Fm-Errore "$app non ha salvato la password: non la comunico alla console (non funzionerebbe). Riprova il comando tra qualche minuto o avvisa Fastmedia. Risposta di ${app}: $pwOut"
  if ($togliUfficiale) { Rimetti-Ufficiale }   # lavoro 59: RustDesk come prima
  return
}
Restart-Service -Name $svcName -ErrorAction SilentlyContinue
$id = ""
for ($i = 0; $i -lt 15 -and -not $id -and (Test-Path -LiteralPath $exe); $i++) { Start-Sleep -Seconds 2; $id = (Fm-Lancia $exe '--get-id') -replace '[^0-9]', '' }
# lavoro 89: prima di togliere RustDesk, FastmediaAssistenza deve esserci ancora e rispondere
if ($conMarchio -and -not (Test-Path -LiteralPath $exe)) { $fmPerche = "il programma e' sparito subito dopo l'installazione"; continue fmGiro }
if ($conMarchio -and -not $id) { $fmPerche = "il programma non risponde (ID non letto)"; continue fmGiro }
$prima = ""; if ($nuovoId -and $old -and $old -ne $id) { $prima = $old }
if ($togliUfficiale -and (-not $id -or (-not $nuovoId -and $id -ne $idVecchio))) {
  Write-Host "Dopo il passaggio a FastmediaAssistenza l'ID non e' piu' quello di prima ($idVecchio, ora $id): rimetto RustDesk com'era. Avvisa Fastmedia."
  Rimetti-Ufficiale
  # lavoro 90 (Decisione 99): come prima, piu' la riga in «Installazioni non riuscite»
  Fm-Esito "Dopo il passaggio a FastmediaAssistenza l'ID non era piu' quello di RustDesk ($idVecchio, ora $id): rimesso RustDesk com'era, PC non registrato. Avvisa Fastmedia."
  return
}
if ($togliUfficiale -and (Test-Path -LiteralPath $rdExe)) {
  # lavoro 90 (Decisione 99): RustDesk non si disinstalla subito (l'antivirus potrebbe togliere FastmediaAssistenza piu' tardi):
  # resta fermo e disattivato col segno del passaggio; dal giorno dopo lo toglie il controllo giornaliero, se FastmediaAssistenza va
  Write-Host "RustDesk resta installato ma fermo e disattivato: lo toglie il controllo giornaliero dal giorno dopo, se FastmediaAssistenza funziona"
  Fm-Parcheggia
  Start-Service -Name $svcName -ErrorAction SilentlyContinue
}
} catch {
  # lavoro 89: un errore non previsto non lascia il PC senza programma acceso
  if ($conMarchio) { $fmPerche = "errore: $($_.Exception.Message)"; continue fmGiro }
  if ($togliUfficiale) { Rimetti-Ufficiale }
  Fm-Errore "Installazione non riuscita ($($_.Exception.Message)). Rilancia il comando o avvisa Fastmedia."
  return
}
break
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

$body = @{ code = 'CODICEprova90abcdefgh'; id = $id; password = $accessPw; hostname = $env:COMPUTERNAME; old_id = $prima; segreto = $seg; info = $info; programma = $app } | ConvertTo-Json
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
    [IO.File]::WriteAllText($gFile, [Text.Encoding]::UTF8.GetString([Convert]::FromBase64String('IyBGYXN0bWVkaWEgQXNzaXN0ZW56YSBSZW1vdGEgLSBjb250cm9sbG8gZ2lvcm5hbGllcm8gZGVsIFBDIChsYXZvcm8gMDkpLiBHaXJhIGNvbWUgU1lTVEVNIChVdGlsaXRhJyBkaSBwaWFuaWZpY2F6aW9uZSkuCiMgTWFuZGEgYWxsYSBjb25zb2xlIGkgZGF0aSBkZWwgUEMuIFNlIHVuIGFtbWluaXN0cmF0b3JlIGhhIGRlY2lzbyB1bmEgdmVyc2lvbmUgbnVvdmEgZGkgUnVzdERlc2ssIGxhIGluc3RhbGxhOgojIHNvbG8gZGFsIHNpdG8gdWZmaWNpYWxlIGRpIFJ1c3REZXNrIChpbmRpcml6em8gc2NyaXR0byBxdWkpLCBzb2xvIGNvbiBsJ2ltcHJvbnRhIGdpdXN0YSBlIGxhIGZpcm1hIGRpIFdpbmRvd3MgdmFsaWRhLAojIG1haSB1bmEgdmVyc2lvbmUgcGl1JyB2ZWNjaGlhLCBtYWkgZHVyYW50ZSB1biBjb2xsZWdhbWVudG8uIERhbGxhIGNvbnNvbGUgYXJyaXZhbm8gc29sbyBpbCBudW1lcm8gZSBsZSBpbXByb250ZS4KIyBMYXZvcm8gODM6IHN1aSBQQyBjb24gRmFzdG1lZGlhQXNzaXN0ZW56YSBhZ2dpb3JuYSBxdWVsbG8sIGNvbiBsZSBzdGVzc2UgcmVnb2xlOiBzb2xvIGRhbGxlIHJlbGVhc2UgZGkKIyBmYXN0bWVkaWEtY2xpZW50IChpbmRpcml6em8gc2NyaXR0byBxdWkpLCBzb2xvIGNvbiBsJ2ltcHJvbnRhIGdpdXN0YSAoaWwgcHJvZ3JhbW1hIG5vbiBlJyBmaXJtYXRvKSwgc3Rlc3NvIElEIGUgc2VydmVyLgojIExhdm9ybyA5MCAoRGVjaXNpb25lIDk5KTogUnVzdERlc2sgbGFzY2lhdG8gZmVybW8gZGEgY29tYW5kbyBvIE1TSSBwYXNzYW5kbyBhIEZhc3RtZWRpYUFzc2lzdGVuemEgc2kgdG9nbGllIGRhbCBnaW9ybm8gZG9wbyBzZQojIEZhc3RtZWRpYUFzc2lzdGVuemEgZnVuemlvbmE7IHNlIEZhc3RtZWRpYUFzc2lzdGVuemEgbm9uIGMnZScgcGl1JyBvIG5vbiBwYXJ0ZSAoYW5jaGUgZG9wbyB1biBhZ2dpb3JuYW1lbnRvKSBzaSByaW1ldHRlIFJ1c3REZXNrCiMgdWZmaWNpYWxlIChyaWFjY2VzbywgbyBpbnN0YWxsYXRvIHNvbG8gZGFsIHNpdG8gZGkgUnVzdERlc2sgY29uIGltcHJvbnRhIGUgZmlybWEpLCBjb24gbGEgcGFzc3dvcmQgbWFuZGF0YSBhbGxhIGNvbnNvbGUuCiRFcnJvckFjdGlvblByZWZlcmVuY2UgPSAiU3RvcCIKJFByb2dyZXNzUHJlZmVyZW5jZSA9ICJTaWxlbnRseUNvbnRpbnVlIgpbTmV0LlNlcnZpY2VQb2ludE1hbmFnZXJdOjpTZWN1cml0eVByb3RvY29sID0gW05ldC5TZWN1cml0eVByb3RvY29sVHlwZV06OlRsczEyCiMgbGF2b3JvIDg0IChEZWNpc2lvbmUgOTYpOiB2ZXJzaW9uZSBkaSBxdWVzdG8gc2NyaXB0LiBMbyBzY3JpcHQgZScgbG8gc3Rlc3NvIHN1IHR1dHRpIGkgUEM7IGNvbnNvbGUgZSBudW1lcm8gZGVsIHNlcnZlcgojIHN0YW5ubyBpbiBnaXJvLmpzb24gYWNjYW50byAoY2FydGVsbGEgZGkgU1lTVEVNKS4gU2kgYWdnaW9ybmEgZGEgc29sbywgc29sbyBkYWxsZSByZWxlYXNlIGRlbCBub3N0cm8gR2l0SHViIChzb3R0bykuCiRnaXJvVmVyID0gMgokbWFzdGVyID0gJ2h0dHA6Ly9sb2NhbGhvc3Q6ODgwMCc7ICRzZWRlID0gJzEnCiRkaXIgPSAiJGVudjp3aW5kaXJcU3lzdGVtMzJcY29uZmlnXHN5c3RlbXByb2ZpbGVcQXBwRGF0YVxMb2NhbFxGYXN0bWVkaWEiCiRsb2cgPSBKb2luLVBhdGggJGRpciAiZ2lyby5sb2ciCmZ1bmN0aW9uIFNjcml2aSgkdCkgeyB0cnkgeyBBZGQtQ29udGVudCAtTGl0ZXJhbFBhdGggJGxvZyAtVmFsdWUgKCJ7MH0gezF9IiAtZiAoR2V0LURhdGUgLUZvcm1hdCAneXl5eS1NTS1kZCBISDptbTpzcycpLCAkdCkgfSBjYXRjaCB7fSB9CnRyeSB7IGlmICgoR2V0LUl0ZW0gLUxpdGVyYWxQYXRoICRsb2cgLUVycm9yQWN0aW9uIFN0b3ApLkxlbmd0aCAtZ3QgMjAwS0IpIHsgUmVtb3ZlLUl0ZW0gLUxpdGVyYWxQYXRoICRsb2cgLUZvcmNlIH0gfSBjYXRjaCB7fQpmdW5jdGlvbiBDb2xsZWdhdG8oJHApIHsgdHJ5IHsgJGkgPSBHZXQtSXRlbSAtTGl0ZXJhbFBhdGggJHAgLUZvcmNlIC1FcnJvckFjdGlvbiBTdG9wOyByZXR1cm4gW2Jvb2xdKCRpLkF0dHJpYnV0ZXMgLWJhbmQgW0lPLkZpbGVBdHRyaWJ1dGVzXTo6UmVwYXJzZVBvaW50KSB9IGNhdGNoIHsgcmV0dXJuICRmYWxzZSB9IH0KJGdqRmlsZSA9IEpvaW4tUGF0aCAkZGlyICJnaXJvLmpzb24iCmlmICgkbWFzdGVyLlN0YXJ0c1dpdGgoJ19fJykgLW9yICRzZWRlLlN0YXJ0c1dpdGgoJ19fJykpIHsKICAjIHNjcmlwdCB1Z3VhbGUgcGVyIHR1dHRpOiBpIGRhdGkgZGVsIFBDIGRhIGdpcm8uanNvbiAobWFpIGRhIHVuIGNvbGxlZ2FtZW50bykKICB0cnkgewogICAgaWYgKENvbGxlZ2F0byAkZ2pGaWxlKSB7IHRocm93ICJnaXJvLmpzb24gZScgdW4gY29sbGVnYW1lbnRvIiB9CiAgICAkZ2ogPSBHZXQtQ29udGVudCAtTGl0ZXJhbFBhdGggJGdqRmlsZSAtUmF3IC1FcnJvckFjdGlvbiBTdG9wIHwgQ29udmVydEZyb20tSnNvbgogICAgaWYgKCIkKCRnai5tYXN0ZXIpIiAtY21hdGNoICdeaHR0cHM/Oi8vW0EtWmEtejAtOS4tXSsoOlswLTldezEsNX0pPyQnKSB7ICRtYXN0ZXIgPSAiJCgkZ2oubWFzdGVyKSIgfSAgICMgaHR0cDogZGVtbyBlIHByb3ZlCiAgICBpZiAoIiQoJGdqLnNlZGUpIiAtY21hdGNoICdeWzAtOV17MSw5fSQnKSB7ICRzZWRlID0gIiQoJGdqLnNlZGUpIiB9CiAgfSBjYXRjaCB7fQogIGlmICgkbWFzdGVyLlN0YXJ0c1dpdGgoJ19fJykgLW9yICRzZWRlLlN0YXJ0c1dpdGgoJ19fJykpIHsgU2NyaXZpICJtYW5jYSBnaXJvLmpzb246IG5pZW50ZSBkYSBmYXJlIChyaWxhbmNpYXJlIGlsIGNvbWFuZG8gZGVsbCdhY2Nlc3NvIGRpcmV0dG8pIjsgcmV0dXJuIH0KfSBlbHNlIHsKICAjIHNjcmlwdCBjb2wgbm9tZSBkZWxsYSBjb25zb2xlIGRlbnRybyAoY29tYW5kbyBvIE1TSSk6IHNjcml2ZSBnaXJvLmpzb24gcGVyIHF1YW5kbyBzaSBhZ2dpb3JuZXJhJyBhIHF1ZWxsbyB1Z3VhbGUgcGVyIHR1dHRpLgogICMgU2VtcHJlLCBub24gc29sbyBzZSBtYW5jYTogdW4gUEMgcGFzc2F0byBhIHVuIGFsdHJvIHNlcnZlciBjb2wgY29tYW5kbyBkZXZlIGF2ZXJlIGkgZGF0aSBkZWwgc2VydmVyIGRpIGFkZXNzbwogIHRyeSB7IGlmICgtbm90IChDb2xsZWdhdG8gJGRpcikgLWFuZCAtbm90IChDb2xsZWdhdG8gJGdqRmlsZSkpIHsgW0lPLkZpbGVdOjpXcml0ZUFsbFRleHQoJGdqRmlsZSwgKEB7IG1hc3RlciA9ICRtYXN0ZXI7IHNlZGUgPSAkc2VkZSB9IHwgQ29udmVydFRvLUpzb24gLUNvbXByZXNzKSkgfSB9IGNhdGNoIHt9Cn0KJHNlZ0ZpbGUgPSBKb2luLVBhdGggJGRpciAicGMtc2VncmV0by50eHQiCiRleGUgPSBKb2luLVBhdGggJGVudjpQcm9ncmFtRmlsZXMgIlJ1c3REZXNrXHJ1c3RkZXNrLmV4ZSIKJHJkRXhlID0gJGV4ZQojIGxhdm9ybyA1OTogY29sIHByb2dyYW1tYSBjb2wgbWFyY2hpbyBzaSBsZWdnb25vIGkgZGF0aSBkYSBGYXN0bWVkaWFBc3Npc3RlbnphIChsYXZvcm8gODM6IGUgc2kgYWdnaW9ybmEgcXVlbGxvKQokZm0gPSBKb2luLVBhdGggJGVudjpQcm9ncmFtRmlsZXMgIkZhc3RtZWRpYUFzc2lzdGVuemFcRmFzdG1lZGlhQXNzaXN0ZW56YS5leGUiCiMgbGF2b3JvIDkwOiBpbCBwcm9ncmFtbWEgc2kgbGFuY2lhIHNvbG8gc2UgYydlJyAobCdhbnRpdmlydXMgcHVvJyB0b2dsaWVybG8gaW4gcXVhbHNpYXNpIG1vbWVudG8pOyB1biBzdW8gZXJyb3JlIG5vbiBmZXJtYSBsbyBzY3JpcHQKZnVuY3Rpb24gTGFuY2lhKCRmLCBbc3RyaW5nW11dJGEpIHsgaWYgKC1ub3QgKFRlc3QtUGF0aCAtTGl0ZXJhbFBhdGggJGYpKSB7IHJldHVybiAiIiB9OyB0cnkgeyByZXR1cm4gKCgmICRmIEBhIHwgT3V0LVN0cmluZykuVHJpbSgpKSB9IGNhdGNoIHsgcmV0dXJuICIiIH0gfQpmdW5jdGlvbiBTZXJ2aXppbygkbikgeyBHZXQtU2VydmljZSAtTmFtZSAkbiAtRXJyb3JBY3Rpb24gU2lsZW50bHlDb250aW51ZSB9CmZ1bmN0aW9uIEdpcmEoJG4pIHsKICAjIGlsIHNlcnZpemlvIGMnZScsIG5vbiBlJyBkaXNhdHRpdmF0byBlIGdpcmEgKHNlIGUnIGZlcm1vIHNpIHByb3ZhIGFkIGF2dmlhcmxvLCBhbCBtYXNzaW1vIDIwIHNlY29uZGkpCiAgJHMgPSBTZXJ2aXppbyAkbgogIGlmICgtbm90ICRzIC1vciAiJCgkcy5TdGFydFR5cGUpIiAtZXEgJ0Rpc2FibGVkJykgeyByZXR1cm4gJGZhbHNlIH0KICBpZiAoIiQoJHMuU3RhdHVzKSIgLW5lICdSdW5uaW5nJykgeyBTdGFydC1TZXJ2aWNlIC1OYW1lICRuIC1FcnJvckFjdGlvbiBTaWxlbnRseUNvbnRpbnVlOyBmb3IgKCRpID0gMDsgJGkgLWx0IDEwIC1hbmQgIiQoKFNlcnZpemlvICRuKS5TdGF0dXMpIiAtbmUgJ1J1bm5pbmcnOyAkaSsrKSB7IFN0YXJ0LVNsZWVwIC1TZWNvbmRzIDIgfSB9CiAgcmV0dXJuICIkKChTZXJ2aXppbyAkbikuU3RhdHVzKSIgLWVxICdSdW5uaW5nJwp9CiRzZWdub0Zlcm1vID0gSm9pbi1QYXRoICRlbnY6UHJvZ3JhbURhdGEgIkZhc3RtZWRpYVxydXN0ZGVzay1mZXJtby50eHQiCiRyZFZhc3NvaW8gPSBKb2luLVBhdGggJGVudjpQcm9ncmFtRGF0YSAiTWljcm9zb2Z0XFdpbmRvd3NcU3RhcnQgTWVudVxQcm9ncmFtc1xTdGFydHVwXFJ1c3REZXNrIFRyYXkubG5rIgokZm1PayA9IChUZXN0LVBhdGggLUxpdGVyYWxQYXRoICRmbSkgLWFuZCAoR2lyYSAnRmFzdG1lZGlhQXNzaXN0ZW56YScpCiRyZEZlcm1vID0gKFRlc3QtUGF0aCAtTGl0ZXJhbFBhdGggJHJkRXhlKSAtYW5kICIkKChTZXJ2aXppbyAnUnVzdERlc2snKS5TdGFydFR5cGUpIiAtZXEgJ0Rpc2FibGVkJwojIEZhc3RtZWRpYUFzc2lzdGVuemEgZXJhIGlsIHByb2dyYW1tYSBkZWwgUEMgKGMnZScgaWwgcHJvZ3JhbW1hLCBpbCBzdW8gc2Vydml6aW8gbyBpbCBzZWdubyBkZWwgcGFzc2FnZ2lvKSBtYSBub24gZnVuemlvbmEsIGUgUnVzdERlc2sKIyBub24gZ2lyYTogaWwgUEMgZScgc2VuemEgcHJvZ3JhbW1hIGFjY2Vzby4gU2kgcmltZXR0ZSBSdXN0RGVzayB1ZmZpY2lhbGUgKHBpdScgc290dG8sIHByaW1hIGRpIHBhcmxhcmUgY29uIGxhIGNvbnNvbGUpCiRmbVRyYWNjZSA9IChUZXN0LVBhdGggLUxpdGVyYWxQYXRoICRmbSkgLW9yIFtib29sXShTZXJ2aXppbyAnRmFzdG1lZGlhQXNzaXN0ZW56YScpIC1vciAoVGVzdC1QYXRoIC1MaXRlcmFsUGF0aCAkc2Vnbm9GZXJtbykKJHJpcGllZ28gPSAiIgppZiAoJGZtVHJhY2NlIC1hbmQgLW5vdCAkZm1PayAtYW5kIC1ub3QgKChUZXN0LVBhdGggLUxpdGVyYWxQYXRoICRyZEV4ZSkgLWFuZCAoR2lyYSAnUnVzdERlc2snKSkpIHsKICAkcmlwaWVnbyA9ICQoaWYgKC1ub3QgKFRlc3QtUGF0aCAtTGl0ZXJhbFBhdGggJGZtKSkgeyAiRmFzdG1lZGlhQXNzaXN0ZW56YSBub24gYydlJyBwaXUnICh0b2x0byBkYWxsJ2FudGl2aXJ1cz8pIiB9IGVsc2UgeyAiaWwgc2Vydml6aW8gZGkgRmFzdG1lZGlhQXNzaXN0ZW56YSBub24gcGFydGUiIH0pCn0KJGNvbk1hcmNoaW8gPSBUZXN0LVBhdGggLUxpdGVyYWxQYXRoICRmbQppZiAoJHJpcGllZ28pIHsgJGNvbk1hcmNoaW8gPSAkZmFsc2UgfQplbHNlaWYgKCRjb25NYXJjaGlvIC1hbmQgJGZtT2sgLWFuZCAkcmRGZXJtbykge30gICAjIFJ1c3REZXNrIGZlcm1vIGFwcG9zdGEgKGxhdm9ybyA5MCk6IGlsIHByb2dyYW1tYSBlJyBGYXN0bWVkaWFBc3Npc3RlbnphLCBsJ0lEIGRpIFJ1c3REZXNrIG5vbiBjb250YQplbHNlaWYgKCRjb25NYXJjaGlvIC1hbmQgKFRlc3QtUGF0aCAtTGl0ZXJhbFBhdGggJGV4ZSkpIHsKICAjIGNvbWUgaWwgY29tYW5kbzogc2UgYydlJyBhbmNoZSBSdXN0RGVzayBjb24gdW4gYWx0cm8gSUQsIGlsIHByb2dyYW1tYSByZWdpc3RyYXRvIGluIGNvbnNvbGUgZScgUnVzdERlc2sKICAkaWRSZCA9IChMYW5jaWEgJGV4ZSAnLS1nZXQtaWQnKSAtcmVwbGFjZSAnW14wLTldJywgJycKICAkaWRGbSA9IChMYW5jaWEgJGZtICctLWdldC1pZCcpIC1yZXBsYWNlICdbXjAtOV0nLCAnJwogIGlmICgkaWRSZCAtYW5kICRpZEZtIC1uZSAkaWRSZCkgeyAkY29uTWFyY2hpbyA9ICRmYWxzZSB9Cn0KaWYgKCRjb25NYXJjaGlvKSB7ICRleGUgPSAkZm0gfQojIGxhdm9ybyA4MzogcmVsZWFzZSBkaSBGYXN0bWVkaWFBc3Npc3RlbnphIGluc3RhbGxhdGEsIGRhbCBzZWdubyBjaGUgbGFzY2lhbm8gY29tYW5kbyBlIE1TSSAodW4gY29sbGVnYW1lbnRvIG5vbiBzaSBsZWdnZSkKJHNlZ25vUmVsID0gSm9pbi1QYXRoICRlbnY6UHJvZ3JhbURhdGEgIkZhc3RtZWRpYVxwcm9ncmFtbWEtcmVsZWFzZS50eHQiCmZ1bmN0aW9uIENvbGxlZ2FtZW50bygkcCkgeyB0cnkgeyAkaSA9IEdldC1JdGVtIC1MaXRlcmFsUGF0aCAkcCAtRm9yY2UgLUVycm9yQWN0aW9uIFN0b3A7IHJldHVybiBbYm9vbF0oJGkuQXR0cmlidXRlcyAtYmFuZCBbSU8uRmlsZUF0dHJpYnV0ZXNdOjpSZXBhcnNlUG9pbnQpIH0gY2F0Y2ggeyByZXR1cm4gJGZhbHNlIH0gfQojIGNhcnRlbGxhIGRpIFNZU1RFTSBvIGRlZ2xpIGFtbWluaXN0cmF0b3JpIChjb21lIEZtLUZpZGF0byBkZWwgY29tYW5kbyksIG5vbiB1biBjb2xsZWdhbWVudG8KZnVuY3Rpb24gRmlkYXRhKCRwKSB7IGlmICgtbm90IChUZXN0LVBhdGggLUxpdGVyYWxQYXRoICRwKSAtb3IgKENvbGxlZ2FtZW50byAkcCkpIHsgcmV0dXJuICRmYWxzZSB9OyB0cnkgeyAkbyA9IChHZXQtQWNsIC1MaXRlcmFsUGF0aCAkcCAtRXJyb3JBY3Rpb24gU3RvcCkuR2V0T3duZXIoW1NlY3VyaXR5LlByaW5jaXBhbC5TZWN1cml0eUlkZW50aWZpZXJdKS5WYWx1ZSB9IGNhdGNoIHsgcmV0dXJuICRmYWxzZSB9OyByZXR1cm4gKEAoJ1MtMS01LTE4JywgJ1MtMS01LTMyLTU0NCcpIC1jb250YWlucyAkbykgfQpmdW5jdGlvbiBMZWdnaVJlbGVhc2UgewogIHRyeSB7CiAgICBpZiAoKENvbGxlZ2FtZW50byAkc2Vnbm9SZWwpIC1vciAtbm90IChGaWRhdGEgKFNwbGl0LVBhdGggLVBhcmVudCAkc2Vnbm9SZWwpKSAtb3IgLW5vdCAoVGVzdC1QYXRoIC1MaXRlcmFsUGF0aCAkc2Vnbm9SZWwpKSB7IHJldHVybiAiIiB9CiAgICAkciA9IChHZXQtQ29udGVudCAtTGl0ZXJhbFBhdGggJHNlZ25vUmVsIC1SYXcgLUVycm9yQWN0aW9uIFN0b3ApLlRyaW0oKQogICAgaWYgKCRyIC1jbWF0Y2ggJ152WzAtOV17MSwzfVwuWzAtOV17MSwzfVwuWzAtOV17MSwzfS1mbVswLTldezEsNH1ceicpIHsgcmV0dXJuICRyIH0KICB9IGNhdGNoIHt9CiAgcmV0dXJuICIiCn0KZnVuY3Rpb24gVmVyc2lvbmVSZWwoJHIpIHsgaWYgKCIkciIgLWNtYXRjaCAnXnYoWzAtOV17MSwzfSlcLihbMC05XXsxLDN9KVwuKFswLTldezEsM30pLWZtKFswLTldezEsNH0pXHonKSB7IHJldHVybiBbdmVyc2lvbl0oInswfS57MX0uezJ9LnszfSIgLWYgJG1hdGNoZXNbMV0sICRtYXRjaGVzWzJdLCAkbWF0Y2hlc1szXSwgJG1hdGNoZXNbNF0pIH07IHJldHVybiAkbnVsbCB9CiRyZWxGbSA9ICQoaWYgKCRjb25NYXJjaGlvKSB7IExlZ2dpUmVsZWFzZSB9IGVsc2UgeyAiIiB9KQppZiAoLW5vdCAoVGVzdC1QYXRoIC1MaXRlcmFsUGF0aCAkc2VnRmlsZSkgLW9yICgtbm90IChUZXN0LVBhdGggLUxpdGVyYWxQYXRoICRleGUpIC1hbmQgLW5vdCAkcmlwaWVnbykpIHsgU2NyaXZpICJtYW5jYSBSdXN0RGVzayBvIGlsIHNlZ3JldG8gZGVsIFBDOiBuaWVudGUgZGEgZmFyZSI7IHJldHVybiB9CiRzZWcgPSAoKEdldC1Db250ZW50IC1MaXRlcmFsUGF0aCAkc2VnRmlsZSAtUmF3KSAtcmVwbGFjZSAnW15BLVphLXowLTlfLV0nLCAnJykKJGlkID0gIiIKIyBsYXZvcm8gOTA6IGNvbCByaXBpZWdvIGwnSUQgcmVnaXN0cmF0byBpbiBjb25zb2xlIGUnIHF1ZWxsbyBkaSBGYXN0bWVkaWFBc3Npc3RlbnphIChzZSByaXNwb25kZSBhbmNvcmEpIG8gcXVlbGxvIHNhbHZhdG8gZGFsIGNvbWFuZG8KJGlkID0gKExhbmNpYSAkKGlmICgkcmlwaWVnbykgeyAkZm0gfSBlbHNlIHsgJGV4ZSB9KSAnLS1nZXQtaWQnKSAtcmVwbGFjZSAnW14wLTldJywgJycKaWYgKC1ub3QgJGlkKSB7IHRyeSB7ICRpZCA9ICgoR2V0LUNvbnRlbnQgLUxpdGVyYWxQYXRoIChKb2luLVBhdGggJGRpciAicGMtaWQudHh0IikgLVJhdykgLXJlcGxhY2UgJ1teMC05XScsICcnKSB9IGNhdGNoIHt9IH0KIyAtLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0gbGF2b3JvIDkwOiBSdXN0RGVzayBmZXJtbyBlIHJpcGllZ28KZnVuY3Rpb24gVG9nbGlSdXN0RGVzayB7CiAgIyBjb21lIGlsIGNvbWFuZG86IFJ1c3REZXNrIG1lc3NvIGNvbCBzdW8gTVNJIHNpIHRvZ2xpZSBjb24gbXNpZXhlYyAoY29uIMKrLS11bmluc3RhbGzCuyBhcHJpcmViYmUgdW5hIGZpbmVzdHJhIGNoZSBkYSBTWVNURU0gbm9uIHZlZGUKICAjIG5lc3N1bm8pOyBzZSBubyBjb24gwqstLXVuaW5zdGFsbMK7LiBQb2kgc2kgYXNwZXR0YSBjaGUgaWwgc2Vydml6aW8gc3BhcmlzY2EgKGFsIG1hc3NpbW8gdW4gbWludXRvKQogICRtc2lSZCA9IEAoR2V0LUNoaWxkSXRlbSAtTGl0ZXJhbFBhdGggJ0hLTE06XFNPRlRXQVJFXE1pY3Jvc29mdFxXaW5kb3dzXEN1cnJlbnRWZXJzaW9uXFVuaW5zdGFsbCcgLUVycm9yQWN0aW9uIFNpbGVudGx5Q29udGludWUgfCBXaGVyZS1PYmplY3QgewogICAgJF8uUFNDaGlsZE5hbWUgLW1hdGNoICdeXHtbMC05QS1GYS1mLV17MzZ9XH0kJyAtYW5kICRfLkdldFZhbHVlKCdXaW5kb3dzSW5zdGFsbGVyJykgLWVxIDEgLWFuZCAkXy5HZXRWYWx1ZSgnRGlzcGxheU5hbWUnKSAtZXEgJ1J1c3REZXNrJyB9IHwgRm9yRWFjaC1PYmplY3QgeyAkXy5QU0NoaWxkTmFtZSB9KQogIHRyeSB7CiAgICBpZiAoJG1zaVJkLkNvdW50KSB7IGZvcmVhY2ggKCRnIGluICRtc2lSZCkgeyAkcSA9IFN0YXJ0LVByb2Nlc3MgLUZpbGVQYXRoICIkZW52OndpbmRpclxTeXN0ZW0zMlxtc2lleGVjLmV4ZSIgLUFyZ3VtZW50TGlzdCAiL3ggJGcgL3FuIC9ub3Jlc3RhcnQgUkVCT09UPVJlYWxseVN1cHByZXNzIiAtUGFzc1RocnU7ICRudWxsID0gJHEuV2FpdEZvckV4aXQoMzAwMDAwKSB9IH0KICAgIGVsc2UgeyAkcSA9IFN0YXJ0LVByb2Nlc3MgLUZpbGVQYXRoICRyZEV4ZSAtQXJndW1lbnRMaXN0ICItLXVuaW5zdGFsbCIgLVBhc3NUaHJ1OyAkbnVsbCA9ICRxLldhaXRGb3JFeGl0KDEyMDAwMCkgfQogIH0gY2F0Y2gge30KICBmb3IgKCRpID0gMDsgJGkgLWx0IDMwIC1hbmQgKFNlcnZpemlvICdSdXN0RGVzaycpOyAkaSsrKSB7IFN0YXJ0LVNsZWVwIC1TZWNvbmRzIDIgfQogIHJldHVybiAtbm90IChTZXJ2aXppbyAnUnVzdERlc2snKQp9CmZ1bmN0aW9uIExlZ2dpU2Vnbm9GZXJtbyB7CiAgIyBkYXRhIGRlbCBwYXNzYWdnaW8gKFVUQykgZGFsIHNlZ25vIGxhc2NpYXRvIGRhIGNvbWFuZG8gbyBNU0k7ICRudWxsIHNlIG1hbmNhLCBub24gZScgbm9zdHJvIG8gbm9uIHNpIGNhcGlzY2UKICB0cnkgewogICAgaWYgKChDb2xsZWdhbWVudG8gJHNlZ25vRmVybW8pIC1vciAtbm90IChGaWRhdGEgKFNwbGl0LVBhdGggLVBhcmVudCAkc2Vnbm9GZXJtbykpIC1vciAtbm90IChUZXN0LVBhdGggLUxpdGVyYWxQYXRoICRzZWdub0Zlcm1vKSkgeyByZXR1cm4gJG51bGwgfQogICAgJHQgPSAoR2V0LUNvbnRlbnQgLUxpdGVyYWxQYXRoICRzZWdub0Zlcm1vIC1SYXcgLUVycm9yQWN0aW9uIFN0b3ApLlRyaW0oKQogICAgaWYgKCR0IC1jbWF0Y2ggJ14oWzAtOV17NH0tWzAtOV17Mn0tWzAtOV17Mn1UWzAtOV17Mn06WzAtOV17Mn06WzAtOV17Mn1aKScpIHsgcmV0dXJuIFtkYXRldGltZV06OlBhcnNlRXhhY3QoJG1hdGNoZXNbMV0sICJ5eXl5LU1NLWRkVEhIOm1tOnNzWiIsIFtHbG9iYWxpemF0aW9uLkN1bHR1cmVJbmZvXTo6SW52YXJpYW50Q3VsdHVyZSwgW0dsb2JhbGl6YXRpb24uRGF0ZVRpbWVTdHlsZXNdJ0FkanVzdFRvVW5pdmVyc2FsLEFzc3VtZVVuaXZlcnNhbCcpIH0KICB9IGNhdGNoIHt9CiAgcmV0dXJuICRudWxsCn0KaWYgKC1ub3QgJHJpcGllZ28gLWFuZCAkZm1PayAtYW5kICRyZEZlcm1vKSB7CiAgIyBSdXN0RGVzayBmZXJtbyBhcHBvc3RhOiBzaSB0b2dsaWUgZGFsIGdpb3JubyBkb3BvIChhbG1lbm8gMjAgb3JlIGRvcG8gaWwgcGFzc2FnZ2lvKSwgc29sbyBzZSBGYXN0bWVkaWFBc3Npc3RlbnphIGZ1bnppb25hLiBTZW56YQogICMgc2Vnbm8gKG8gY29uIHVuYSBkYXRhIGNoZSBub24gdG9ybmEpIHNpIGxhc2NpYSBjb20nZScKICAkcXVhbmRvID0gTGVnZ2lTZWdub0Zlcm1vCiAgJG9yYSA9IChHZXQtRGF0ZSkuVG9Vbml2ZXJzYWxUaW1lKCkKICBpZiAoLW5vdCAkcXVhbmRvIC1vciAkcXVhbmRvIC1ndCAkb3JhLkFkZE1pbnV0ZXMoMTApKSB7IFNjcml2aSAiUnVzdERlc2sgZmVybW8gc2VuemEgdW4gc2Vnbm8gdmFsaWRvIGRlbCBwYXNzYWdnaW86IGxvIGxhc2NpbyIgfQogIGVsc2VpZiAoKCRvcmEgLSAkcXVhbmRvKS5Ub3RhbEhvdXJzIC1sdCAyMCkgeyBTY3JpdmkgIlJ1c3REZXNrIGZlcm1vIGRhbCAkKCRxdWFuZG8uVG9TdHJpbmcoJ3MnKSlaOiBzaSB0b2dsaWUgZGFsIGdpb3JubyBkb3BvIiB9CiAgZWxzZWlmIChUb2dsaVJ1c3REZXNrKSB7IFJlbW92ZS1JdGVtIC1MaXRlcmFsUGF0aCAkc2Vnbm9GZXJtbyAtRm9yY2UgLUVycm9yQWN0aW9uIFNpbGVudGx5Q29udGludWU7IFNjcml2aSAiUnVzdERlc2sgdG9sdG86IEZhc3RtZWRpYUFzc2lzdGVuemEgZnVuemlvbmEgZGFsICQoJHF1YW5kby5Ub1N0cmluZygncycpKVoiIH0KICBlbHNlIHsgU2NyaXZpICJSdXN0RGVzayBub24gc2kgZScgZGlzaW5zdGFsbGF0bzogcmVzdGEgZmVybW8gZSBkaXNhdHRpdmF0byAoc2kgcmlwcm92YSBhbCBwcm9zc2ltbyBnaXJvKSIgfQp9CmZ1bmN0aW9uIENvcGlhQ29uZmlnIHsKICAjIGNvbmZpZ3VyYXppb25lIGRlbCBzZXJ2aXppbyBkaSBGYXN0bWVkaWFBc3Npc3RlbnphIHN1IFJ1c3REZXNrIChzdGVzc28gSUQsIGNoaWF2ZSwgc2VydmVyIGUgcGFzc3dvcmQpLCBjb21lIGZhIGlsIGNvbWFuZG8gYWwgY29udHJhcmlvLgogICMgU29sbyBsZSBjYXJ0ZWxsZSBkZWkgc2Vydml6aSwgbmllbnRlIGNvbGxlZ2FtZW50aQogIGZvcmVhY2ggKCRyIGluIEAoIiRlbnY6d2luZGlyXFNlcnZpY2VQcm9maWxlc1xMb2NhbFNlcnZpY2VcQXBwRGF0YVxSb2FtaW5nIiwgIiRlbnY6d2luZGlyXFN5c3RlbTMyXGNvbmZpZ1xzeXN0ZW1wcm9maWxlXEFwcERhdGFcUm9hbWluZyIpKSB7CiAgICAkZGEgPSBKb2luLVBhdGggJHIgIkZhc3RtZWRpYUFzc2lzdGVuemFcY29uZmlnIjsgJGEgPSBKb2luLVBhdGggJHIgIlJ1c3REZXNrXGNvbmZpZyIKICAgIGlmICgtbm90IChUZXN0LVBhdGggLUxpdGVyYWxQYXRoIChKb2luLVBhdGggJGRhICJGYXN0bWVkaWFBc3Npc3RlbnphLnRvbWwiKSkpIHsgY29udGludWUgfQogICAgaWYgKChDb2xsZWdhbWVudG8gJHIpIC1vciAoQ29sbGVnYW1lbnRvIChKb2luLVBhdGggJHIgIkZhc3RtZWRpYUFzc2lzdGVuemEiKSkgLW9yIChDb2xsZWdhbWVudG8gJGRhKSAtb3IgKENvbGxlZ2FtZW50byAoSm9pbi1QYXRoICRyICJSdXN0RGVzayIpKSAtb3IgKENvbGxlZ2FtZW50byAkYSkpIHsgU2NyaXZpICJzYWx0byAkZGEgKGNvbGxlZ2FtZW50byBpbmF0dGVzbykiOyBjb250aW51ZSB9CiAgICB0cnkgewogICAgICBOZXctSXRlbSAtSXRlbVR5cGUgRGlyZWN0b3J5IC1Gb3JjZSAtUGF0aCAkYSB8IE91dC1OdWxsCiAgICAgIEdldC1DaGlsZEl0ZW0gLUxpdGVyYWxQYXRoICRkYSAtRmlsZSAtRm9yY2UgLUVycm9yQWN0aW9uIFN0b3AgfCBXaGVyZS1PYmplY3QgeyAkXy5OYW1lIC1saWtlICdGYXN0bWVkaWFBc3Npc3RlbnphKi50b21sJyAtYW5kIC1ub3QgKENvbGxlZ2FtZW50byAkXy5GdWxsTmFtZSkgfSB8IEZvckVhY2gtT2JqZWN0IHsKICAgICAgICAkZiA9IEpvaW4tUGF0aCAkYSAoJF8uTmFtZSAtcmVwbGFjZSAnXkZhc3RtZWRpYUFzc2lzdGVuemEnLCAnUnVzdERlc2snKQogICAgICAgIGlmIChDb2xsZWdhbWVudG8gJGYpIHsgW0lPLkZpbGVdOjpEZWxldGUoJGYpIH0KICAgICAgICBDb3B5LUl0ZW0gLUxpdGVyYWxQYXRoICRfLkZ1bGxOYW1lIC1EZXN0aW5hdGlvbiAkZiAtRm9yY2UgfQogICAgfSBjYXRjaCB7IFNjcml2aSAiY29uZmlndXJhemlvbmUgbm9uIGNvcGlhdGEgZGEgJCgkZGEpOiAkKCRfLkV4Y2VwdGlvbi5NZXNzYWdlKSIgfQogIH0KfQpmdW5jdGlvbiBDb2xsZWdhbWVudGkgewogICMgdW4gc29sbyBjb2xsZWdhbWVudG8gwqtBc3Npc3RlbnphIEZhc3RtZWRpYcK7IChEZWNpc2lvbmkgNzgtNzkpLCBvcmEgdmVyc28gUnVzdERlc2sgY29uIGwnaWNvbmEgRmFzdG1lZGlhOyB2aWEgcXVlbGxpIG1lc3NpIGRhIFJ1c3REZXNrCiAgdHJ5IHsKICAgICRzaCA9IE5ldy1PYmplY3QgLUNvbU9iamVjdCBXU2NyaXB0LlNoZWxsOyAkaWNvID0gSm9pbi1QYXRoICRlbnY6UHJvZ3JhbURhdGEgIkZhc3RtZWRpYVxmYXN0bWVkaWEuaWNvIgogICAgJG1lbnUgPSBKb2luLVBhdGggJGVudjpQcm9ncmFtRGF0YSAiTWljcm9zb2Z0XFdpbmRvd3NcU3RhcnQgTWVudVxQcm9ncmFtcyI7ICRkZXNrID0gSm9pbi1QYXRoICRlbnY6UFVCTElDICJEZXNrdG9wIgogICAgZm9yZWFjaCAoJGQgaW4gQCgkbWVudSwgJGRlc2spKSB7CiAgICAgIGlmICgtbm90IChUZXN0LVBhdGggLUxpdGVyYWxQYXRoICRkKSkgeyBjb250aW51ZSB9CiAgICAgICRsID0gJHNoLkNyZWF0ZVNob3J0Y3V0KChKb2luLVBhdGggJGQgIkFzc2lzdGVuemEgRmFzdG1lZGlhLmxuayIpKTsgJGwuVGFyZ2V0UGF0aCA9ICRyZEV4ZTsgJGwuQXJndW1lbnRzID0gIiI7ICRsLldvcmtpbmdEaXJlY3RvcnkgPSAoU3BsaXQtUGF0aCAtUGFyZW50ICRyZEV4ZSkKICAgICAgJGwuRGVzY3JpcHRpb24gPSAiQXNzaXN0ZW56YSByZW1vdGEgRmFzdG1lZGlhIjsgJGwuSWNvbkxvY2F0aW9uID0gJChpZiAoVGVzdC1QYXRoIC1MaXRlcmFsUGF0aCAkaWNvKSB7ICIkaWNvLDAiIH0gZWxzZSB7ICIkcmRFeGUsMCIgfSk7ICRsLlNhdmUoKQogICAgICAkdiA9IEpvaW4tUGF0aCAkZCAiUnVzdERlc2subG5rIjsgdHJ5IHsgaWYgKChUZXN0LVBhdGggLUxpdGVyYWxQYXRoICR2KSAtYW5kICRzaC5DcmVhdGVTaG9ydGN1dCgkdikuVGFyZ2V0UGF0aCAtZXEgJHJkRXhlKSB7IFJlbW92ZS1JdGVtIC1MaXRlcmFsUGF0aCAkdiAtRm9yY2UgfSB9IGNhdGNoIHt9CiAgICB9CiAgICAkYyA9IEpvaW4tUGF0aCAkbWVudSAiUnVzdERlc2siOyAkdiA9IEpvaW4tUGF0aCAkYyAiUnVzdERlc2subG5rIgogICAgaWYgKChUZXN0LVBhdGggLUxpdGVyYWxQYXRoICR2KSAtYW5kICRzaC5DcmVhdGVTaG9ydGN1dCgkdikuVGFyZ2V0UGF0aCAtZXEgJHJkRXhlKSB7CiAgICAgIFJlbW92ZS1JdGVtIC1MaXRlcmFsUGF0aCAkdiwgKEpvaW4tUGF0aCAkYyAiVW5pbnN0YWxsIFJ1c3REZXNrLmxuayIpIC1Gb3JjZSAtRXJyb3JBY3Rpb24gU2lsZW50bHlDb250aW51ZQogICAgICBpZiAoLW5vdCBAKEdldC1DaGlsZEl0ZW0gLUxpdGVyYWxQYXRoICRjIC1Gb3JjZSAtRXJyb3JBY3Rpb24gU2lsZW50bHlDb250aW51ZSkuQ291bnQpIHsgUmVtb3ZlLUl0ZW0gLUxpdGVyYWxQYXRoICRjIC1Gb3JjZSAtRXJyb3JBY3Rpb24gU2lsZW50bHlDb250aW51ZSB9CiAgICB9CiAgfSBjYXRjaCB7IFNjcml2aSAiY29sbGVnYW1lbnRvIG5vbiBzaXN0ZW1hdG86ICQoJF8uRXhjZXB0aW9uLk1lc3NhZ2UpIiB9Cn0KZnVuY3Rpb24gUmlhY2NlbmRpIHsKICAjIFJ1c3REZXNrIGF1dG9tYXRpY28gZSBhdnZpYXRvIChzdGVzc28gSUQgZSBzZXJ2ZXIgZGkgRmFzdG1lZGlhQXNzaXN0ZW56YSksIHZhc3NvaW8gYWxsJ2F2dmlvIGRpIFdpbmRvd3MsIGNvbGxlZ2FtZW50bzsgdmlhIGlsIHNlZ25vLgogICMgRmFzdG1lZGlhQXNzaXN0ZW56YSByZXN0YSBmZXJtbzogbWFpIGR1ZSBwcm9ncmFtbWkgYWNjZXNpIGNvbiBsbyBzdGVzc28gSUQKICBTdG9wLVNlcnZpY2UgLU5hbWUgRmFzdG1lZGlhQXNzaXN0ZW56YSAtRm9yY2UgLUVycm9yQWN0aW9uIFNpbGVudGx5Q29udGludWUKICBHZXQtUHJvY2VzcyAtTmFtZSBGYXN0bWVkaWFBc3Npc3RlbnphIC1FcnJvckFjdGlvbiBTaWxlbnRseUNvbnRpbnVlIHwgU3RvcC1Qcm9jZXNzIC1Gb3JjZSAtRXJyb3JBY3Rpb24gU2lsZW50bHlDb250aW51ZQogIGlmIChTZXJ2aXppbyAnRmFzdG1lZGlhQXNzaXN0ZW56YScpIHsKICAgIGlmIChUZXN0LVBhdGggLUxpdGVyYWxQYXRoICRmbSkgeyB0cnkgeyBTZXQtU2VydmljZSAtTmFtZSBGYXN0bWVkaWFBc3Npc3RlbnphIC1TdGFydHVwVHlwZSBEaXNhYmxlZCAtRXJyb3JBY3Rpb24gU3RvcCB9IGNhdGNoIHt9IH0KICAgIGVsc2UgeyB0cnkgeyAmICIkZW52OndpbmRpclxTeXN0ZW0zMlxzYy5leGUiIGRlbGV0ZSBGYXN0bWVkaWFBc3Npc3RlbnphIHwgT3V0LU51bGwgfSBjYXRjaCB7fSB9CiAgfQogIFN0b3AtU2VydmljZSAtTmFtZSBSdXN0RGVzayAtRm9yY2UgLUVycm9yQWN0aW9uIFNpbGVudGx5Q29udGludWUKICBDb3BpYUNvbmZpZwogIHRyeSB7IFNldC1TZXJ2aWNlIC1OYW1lIFJ1c3REZXNrIC1TdGFydHVwVHlwZSBBdXRvbWF0aWMgLUVycm9yQWN0aW9uIFN0b3AgfSBjYXRjaCB7fQogIFN0YXJ0LVNlcnZpY2UgLU5hbWUgUnVzdERlc2sgLUVycm9yQWN0aW9uIFNpbGVudGx5Q29udGludWUKICBmb3IgKCRpID0gMDsgJGkgLWx0IDE1IC1hbmQgIiQoKFNlcnZpemlvICdSdXN0RGVzaycpLlN0YXR1cykiIC1uZSAnUnVubmluZyc7ICRpKyspIHsgU3RhcnQtU2xlZXAgLVNlY29uZHMgMiB9CiAgdHJ5IHsKICAgIGlmICgoVGVzdC1QYXRoIC1MaXRlcmFsUGF0aCAoU3BsaXQtUGF0aCAtUGFyZW50ICRyZFZhc3NvaW8pIC1QYXRoVHlwZSBDb250YWluZXIpIC1hbmQgLW5vdCAoVGVzdC1QYXRoIC1MaXRlcmFsUGF0aCAkcmRWYXNzb2lvKSkgewogICAgICAkdiA9IChOZXctT2JqZWN0IC1Db21PYmplY3QgV1NjcmlwdC5TaGVsbCkuQ3JlYXRlU2hvcnRjdXQoJHJkVmFzc29pbyk7ICR2LlRhcmdldFBhdGggPSAkcmRFeGU7ICR2LkFyZ3VtZW50cyA9ICItLXRyYXkiOyAkdi5Xb3JraW5nRGlyZWN0b3J5ID0gKFNwbGl0LVBhdGggLVBhcmVudCAkcmRFeGUpOyAkdi5TYXZlKCkKICAgIH0KICAgICRmdiA9IEpvaW4tUGF0aCAoU3BsaXQtUGF0aCAtUGFyZW50ICRyZFZhc3NvaW8pICJGYXN0bWVkaWFBc3Npc3RlbnphIFRyYXkubG5rIgogICAgaWYgKFRlc3QtUGF0aCAtTGl0ZXJhbFBhdGggJGZ2KSB7IFJlbW92ZS1JdGVtIC1MaXRlcmFsUGF0aCAkZnYgLUZvcmNlIC1FcnJvckFjdGlvbiBTaWxlbnRseUNvbnRpbnVlIH0KICB9IGNhdGNoIHt9CiAgUmVtb3ZlLUl0ZW0gLUxpdGVyYWxQYXRoICRzZWdub0Zlcm1vIC1Gb3JjZSAtRXJyb3JBY3Rpb24gU2lsZW50bHlDb250aW51ZQogIENvbGxlZ2FtZW50aQp9CmZ1bmN0aW9uIFBhc3N3b3JkIHsKICAjIHBhc3N3b3JkIHBlcm1hbmVudGUgbnVvdmEsIGNvbWUgaWwgY29tYW5kbzogwqtEb25lIcK7ID0gc2FsdmF0YSBkYWwgc2Vydml6aW87IHNlIG5vbiBzY3JpdmUgbmllbnRlIHNpIGd1YXJkYSBpbCBmaWxlIGRlbCBzZXJ2aXppbwogICRjaGFycyA9ICJBQkNERUZHSEpLTE1OUFFSU1RVVldYWVphYmNkZWZnaGlqa21ub3BxcnN0dXZ3eHl6MjM0NTY3ODkiLlRvQ2hhckFycmF5KCkKICAkYiA9IE5ldy1PYmplY3QgYnl0ZVtdIDIwOyBbU2VjdXJpdHkuQ3J5cHRvZ3JhcGh5LlJhbmRvbU51bWJlckdlbmVyYXRvcl06OkNyZWF0ZSgpLkdldEJ5dGVzKCRiKQogICRwdyA9IC1qb2luICgkYiB8IEZvckVhY2gtT2JqZWN0IHsgJGNoYXJzWyRfICUgJGNoYXJzLkxlbmd0aF0gfSkKICAkZnMgPSBAKCIkZW52OndpbmRpclxTZXJ2aWNlUHJvZmlsZXNcTG9jYWxTZXJ2aWNlXEFwcERhdGFcUm9hbWluZ1xSdXN0RGVza1xjb25maWdcUnVzdERlc2sudG9tbCIsICIkZW52OndpbmRpclxTeXN0ZW0zMlxjb25maWdcc3lzdGVtcHJvZmlsZVxBcHBEYXRhXFJvYW1pbmdcUnVzdERlc2tcY29uZmlnXFJ1c3REZXNrLnRvbWwiKQogIGZvciAoJGsgPSAwOyAkayAtbHQgNDsgJGsrKykgewogICAgZm9yICgkaSA9IDA7ICRpIC1sdCAxNSAtYW5kICIkKChTZXJ2aXppbyAnUnVzdERlc2snKS5TdGF0dXMpIiAtbmUgJ1J1bm5pbmcnOyAkaSsrKSB7IFN0YXJ0LVNsZWVwIC1TZWNvbmRzIDIgfQogICAgU3RhcnQtU2xlZXAgLVNlY29uZHMgKDIgKyAyICogJGspCiAgICAkcHJpbWEgPSBAKCRmcyB8IEZvckVhY2gtT2JqZWN0IHsgJGl0ID0gR2V0LUl0ZW0gLUxpdGVyYWxQYXRoICRfIC1FcnJvckFjdGlvbiBTaWxlbnRseUNvbnRpbnVlOyBpZiAoJGl0KSB7ICRpdC5MYXN0V3JpdGVUaW1lVXRjIH0gZWxzZSB7ICRudWxsIH0gfSkKICAgICRvdXQgPSBMYW5jaWEgJHJkRXhlICctLXBhc3N3b3JkJywgJHB3CiAgICBpZiAoJG91dCAtbWF0Y2ggJ0RvbmUhJykgeyByZXR1cm4gJHB3IH0KICAgIGlmICgtbm90ICRvdXQpIHsKICAgICAgU3RhcnQtU2xlZXAgLVNlY29uZHMgMwogICAgICAkZG9wbyA9IEAoJGZzIHwgRm9yRWFjaC1PYmplY3QgeyAkaXQgPSBHZXQtSXRlbSAtTGl0ZXJhbFBhdGggJF8gLUVycm9yQWN0aW9uIFNpbGVudGx5Q29udGludWU7IGlmICgkaXQpIHsgJGl0Lkxhc3RXcml0ZVRpbWVVdGMgfSBlbHNlIHsgJG51bGwgfSB9KQogICAgICBmb3IgKCRqID0gMDsgJGogLWx0ICRmcy5Db3VudDsgJGorKykgeyBpZiAoJGRvcG9bJGpdIC1hbmQgJGRvcG9bJGpdIC1uZSAkcHJpbWFbJGpdKSB7IHJldHVybiAkcHcgfSB9CiAgICB9CiAgICBTY3JpdmkgInBhc3N3b3JkIG5vbiBzYWx2YXRhIGRhIFJ1c3REZXNrICgkb3V0KSwgcmlwcm92byIKICB9CiAgcmV0dXJuICIiCn0KZnVuY3Rpb24gUmlwaWVnbygkcGVyY2hlLCAkdWZmKSB7CiAgIyBSdXN0RGVzayB1ZmZpY2lhbGUgYWwgcG9zdG8gZGkgRmFzdG1lZGlhQXNzaXN0ZW56YTogcmlhY2Nlc28gc2UgYydlJywgc2Ugbm8gaW5zdGFsbGF0byAoc29sbyBjb24gdmVyc2lvbmUgZSBpbXByb250ZSBkYWxsYSBjb25zb2xlLAogICMgZGFsIHNpdG8gdWZmaWNpYWxlIGRpIFJ1c3REZXNrLCBmaXJtYSBkaSBXaW5kb3dzIHZhbGlkYSkuIFJlc3RpdHVpc2NlIGlsIG1vdGl2byBwZXIgbGEgY29uc29sZQogICRtb3Rpdm8gPSAiUnVzdERlc2sgdWZmaWNpYWxlIHJpbWVzc28gZGFsIGNvbnRyb2xsbyBkZWwgUEMgYWwgcG9zdG8gZGkgRmFzdG1lZGlhQXNzaXN0ZW56YSwgcHJvYmFiaWxtZW50ZSB0b2x0byBkYWxsJ2FudGl2aXJ1czogYWdnaXVuZ2VyZSBsYSByZWdvbGEgS2FzcGVyc2t5IChkb2NzL2thc3BlcnNreS5tZCkgZSByaWxhbmNpYXJlIGlsIGNvbWFuZG8uIE1vdGl2bzogJHBlcmNoZSIKICBTY3JpdmkgJG1vdGl2bwogIGlmICgtbm90IChUZXN0LVBhdGggLUxpdGVyYWxQYXRoICRyZEV4ZSkpIHsKICAgICR2ID0gIiQoJHVmZi52ZXJzaW9uZSkiCiAgICBpZiAoJHYgLWNub3RtYXRjaCAnXlswLTldezEsM31cLlswLTldezEsM31cLlswLTldezEsM31ceicpIHsgcmV0dXJuICIkbW90aXZvOyBSdXN0RGVzayBub24gaW5zdGFsbGF0bzogbGEgY29uc29sZSBub24gaGEgZGF0byBsYSB2ZXJzaW9uZSIgfQogICAgJG5vbWUgPSAicnVzdGRlc2stJHYteDg2XzY0LmV4ZSI7ICRhdHRlc28gPSAiJCgkdWZmLmltcHJvbnRlLiRub21lKSIKICAgIGlmICgkYXR0ZXNvIC1jbm90bWF0Y2ggJ15bMC05YS1mQS1GXXs2NH1ceicpIHsgcmV0dXJuICIkbW90aXZvOyBSdXN0RGVzayBub24gaW5zdGFsbGF0bzogaW1wcm9udGEgbWFuY2FudGUiIH0KICAgICRhZ2cgPSBKb2luLVBhdGggJGRpciAiYWdnaW9ybmFtZW50byI7IE5ldy1JdGVtIC1JdGVtVHlwZSBEaXJlY3RvcnkgLUZvcmNlIC1QYXRoICRhZ2cgfCBPdXQtTnVsbAogICAgJGVudjpURU1QID0gJGFnZzsgJGVudjpUTVAgPSAkYWdnICAgIyBjb21lIHBlciBsJ2FnZ2lvcm5hbWVudG86IEM6XFdpbmRvd3NcVGVtcCBsYSBzY3Jpdm9ubyBhbmNoZSBnbGkgdXRlbnRpCiAgICAkZiA9IEpvaW4tUGF0aCAkYWdnICRub21lCiAgICBSZW1vdmUtSXRlbSAtTGl0ZXJhbFBhdGggJGYgLUZvcmNlIC1FcnJvckFjdGlvbiBTaWxlbnRseUNvbnRpbnVlCiAgICB0cnkgeyBJbnZva2UtV2ViUmVxdWVzdCAtVXJpICJodHRwczovL2dpdGh1Yi5jb20vcnVzdGRlc2svcnVzdGRlc2svcmVsZWFzZXMvZG93bmxvYWQvJHYvJG5vbWUiIC1PdXRGaWxlICRmIC1Vc2VCYXNpY1BhcnNpbmcgLVRpbWVvdXRTZWMgNjAwIH0gY2F0Y2ggeyByZXR1cm4gIiRtb3Rpdm87IFJ1c3REZXNrIG5vbiBpbnN0YWxsYXRvOiBkb3dubG9hZCBub24gcml1c2NpdG8iIH0KICAgIGlmICgoR2V0LUZpbGVIYXNoIC1MaXRlcmFsUGF0aCAkZiAtQWxnb3JpdGhtIFNIQTI1NikuSGFzaCAtbmUgJGF0dGVzby5Ub1VwcGVyKCkpIHsgUmVtb3ZlLUl0ZW0gLUxpdGVyYWxQYXRoICRmIC1Gb3JjZSAtRXJyb3JBY3Rpb24gU2lsZW50bHlDb250aW51ZTsgcmV0dXJuICIkbW90aXZvOyBSdXN0RGVzayBub24gaW5zdGFsbGF0bzogaW1wcm9udGEgZGl2ZXJzYSIgfQogICAgJGZpcm1hID0gR2V0LUF1dGhlbnRpY29kZVNpZ25hdHVyZSAtTGl0ZXJhbFBhdGggJGYKICAgIGlmICgkZmlybWEuU3RhdHVzIC1uZSAnVmFsaWQnKSB7IFJlbW92ZS1JdGVtIC1MaXRlcmFsUGF0aCAkZiAtRm9yY2UgLUVycm9yQWN0aW9uIFNpbGVudGx5Q29udGludWU7IHJldHVybiAiJG1vdGl2bzsgUnVzdERlc2sgbm9uIGluc3RhbGxhdG86IGZpcm1hIG5vbiB2YWxpZGEgKCQoJGZpcm1hLlN0YXR1cykpIiB9CiAgICBDb3BpYUNvbmZpZyAgICMgcHJpbWEgZGVsbCdpbnN0YWxsYXppb25lOiBSdXN0RGVzayBwYXJ0ZSBnaWEnIGNvbiBsJ0lEIGUgaWwgc2VydmVyIGRpIEZhc3RtZWRpYUFzc2lzdGVuemEKICAgIFNjcml2aSAiaW5zdGFsbG8gJG5vbWUgKGZpcm1hdG8gZGEgJCgkZmlybWEuU2lnbmVyQ2VydGlmaWNhdGUuU3ViamVjdCkpIgogICAgJHByID0gU3RhcnQtUHJvY2VzcyAtRmlsZVBhdGggJGYgLUFyZ3VtZW50TGlzdCAiLS1zaWxlbnQtaW5zdGFsbCIgLVBhc3NUaHJ1CiAgICBmb3IgKCRpID0gMDsgJGkgLWx0IDkwOyAkaSsrKSB7CiAgICAgIFN0YXJ0LVNsZWVwIC1TZWNvbmRzIDIKICAgICAgaWYgKC1ub3QgJHByLkhhc0V4aXRlZCkgeyBjb250aW51ZSB9CiAgICAgIGlmICgtbm90IEAoR2V0LUNpbUluc3RhbmNlIFdpbjMyX1Byb2Nlc3MgLUZpbHRlciAiTmFtZSBMSUtFICdydXN0ZGVzayUnIiAtRXJyb3JBY3Rpb24gU2lsZW50bHlDb250aW51ZSB8IFdoZXJlLU9iamVjdCB7ICIkKCRfLkNvbW1hbmRMaW5lKSIgLW1hdGNoICctLXNpbGVudC1pbnN0YWxsJyB9KS5Db3VudCAtYW5kIChUZXN0LVBhdGggLUxpdGVyYWxQYXRoICRyZEV4ZSkgLWFuZCAoKFNlcnZpemlvICdSdXN0RGVzaycpIC1vciAkaSAtZ2UgMTApKSB7IGJyZWFrIH0KICAgIH0KICAgIFJlbW92ZS1JdGVtIC1MaXRlcmFsUGF0aCAkZiAtRm9yY2UgLUVycm9yQWN0aW9uIFNpbGVudGx5Q29udGludWUKICAgIGlmICgtbm90IChUZXN0LVBhdGggLUxpdGVyYWxQYXRoICRyZEV4ZSkpIHsgcmV0dXJuICIkbW90aXZvOyBSdXN0RGVzayBub24gaW5zdGFsbGF0bzogaW5zdGFsbGF6aW9uZSBub24gcml1c2NpdGEiIH0KICB9CiAgaWYgKC1ub3QgKFNlcnZpemlvICdSdXN0RGVzaycpKSB7CiAgICB0cnkgeyBOZXctU2VydmljZSAtTmFtZSBSdXN0RGVzayAtQmluYXJ5UGF0aE5hbWUgImAiJHJkRXhlYCIgLS1zZXJ2aWNlIiAtRGlzcGxheU5hbWUgIlJ1c3REZXNrIFNlcnZpY2UiIC1TdGFydHVwVHlwZSBBdXRvbWF0aWMgfCBPdXQtTnVsbCB9IGNhdGNoIHsgU2NyaXZpICJzZXJ2aXppbyBSdXN0RGVzayBub24gY3JlYXRvOiAkKCRfLkV4Y2VwdGlvbi5NZXNzYWdlKSIgfQogIH0KICBSaWFjY2VuZGkKICAkc2NyaXB0OnB3TnVvdmEgPSBQYXNzd29yZAogICRpZFIgPSAiIgogIGZvciAoJGkgPSAwOyAkaSAtbHQgMTUgLWFuZCAtbm90ICRpZFI7ICRpKyspIHsgU3RhcnQtU2xlZXAgLVNlY29uZHMgMjsgJGlkUiA9IChMYW5jaWEgJHJkRXhlICctLWdldC1pZCcpIC1yZXBsYWNlICdbXjAtOV0nLCAnJyB9CiAgaWYgKCRpZFIgLWFuZCAkaWQgLWFuZCAkaWRSIC1uZSAkaWQpIHsgJHNjcmlwdDpwd051b3ZhID0gIiI7IHJldHVybiAiJG1vdGl2bzsgYXR0ZW56aW9uZTogUnVzdERlc2sgaGEgdW4gYWx0cm8gSUQgKCRpZCwgb3JhICRpZFIpIiB9CiAgaWYgKC1ub3QgJHNjcmlwdDpwd051b3ZhKSB7IHJldHVybiAiJG1vdGl2bzsgUnVzdERlc2sgYWNjZXNvIG1hIGxhIHBhc3N3b3JkIG5vbiBlJyBzdGF0YSBzYWx2YXRhIiB9CiAgcmV0dXJuICRtb3Rpdm8KfQokcHdOdW92YSA9ICIiCiRtb3Rpdm9SaXBpZWdvID0gIiIKaWYgKCRyaXBpZWdvIC1hbmQgKFRlc3QtUGF0aCAtTGl0ZXJhbFBhdGggJHJkRXhlKSkgewogICMgcHJpbWEgZGkgdHV0dG8sIGFuY2hlIHNlbnphIGNvbnNvbGU6IFJ1c3REZXNrIHJpYWNjZXNvIHN1Yml0byAoaW5zdGFsbGFybG8gaW52ZWNlIHNlcnZlIGxhIHZlcnNpb25lIGRhbGxhIGNvbnNvbGUpCiAgJG1vdGl2b1JpcGllZ28gPSBSaXBpZWdvICRyaXBpZWdvICRudWxsCiAgJGV4ZSA9ICRyZEV4ZQp9CmZ1bmN0aW9uIFZlcnNpb25lUkQgeyB0cnkgeyAkdiA9IChHZXQtSXRlbSAtTGl0ZXJhbFBhdGggJGV4ZSkuVmVyc2lvbkluZm8uUHJvZHVjdFZlcnNpb247IGlmICgiJHYiIC1jbWF0Y2ggJ15bMC05XXsxLDN9XC5bMC05XXsxLDN9XC5bMC05XXsxLDN9JykgeyByZXR1cm4gJG1hdGNoZXNbMF0gfSB9IGNhdGNoIHt9OyByZXR1cm4gIiIgfQokdmVyUkQgPSBWZXJzaW9uZVJECiRtc2kgPSAkZmFsc2UKdHJ5IHsgJGsgPSBHZXQtSXRlbVByb3BlcnR5ICdIS0xNOlxTT0ZUV0FSRVxNaWNyb3NvZnRcV2luZG93c1xDdXJyZW50VmVyc2lvblxVbmluc3RhbGxcUnVzdERlc2snIC1FcnJvckFjdGlvbiBTdG9wOyAkbXNpID0gKCRrLldpbmRvd3NJbnN0YWxsZXIgLWVxIDEpIH0gY2F0Y2gge30KJGluZm8gPSBAe30KIyBpbmZvcm1hemlvbmkgZGVsIFBDIHBlciBsYSBzY2hlZGEgaW4gY29uc29sZSAoc29sYSBsZXR0dXJhOiBoYXJkd2FyZSwgc2lzdGVtYSwgbGljZW56ZSwgZGlzY2hpOyBuaWVudGUgZmlsZSBwZXJzb25hbGkpCnRyeSB7ICRjcyA9IEdldC1DaW1JbnN0YW5jZSBXaW4zMl9Db21wdXRlclN5c3RlbTsgJGluZm8ucHJvZHV0dG9yZSA9ICIkKCRjcy5NYW51ZmFjdHVyZXIpIjsgJGluZm8ubW9kZWxsbyA9ICIkKCRjcy5Nb2RlbCkiOyAkaW5mby5yYW0gPSAiJChbbWF0aF06OlJvdW5kKCRjcy5Ub3RhbFBoeXNpY2FsTWVtb3J5LzFHQiwxKSkgR0IiOyAkaW5mby5kb21pbmlvID0gIiQoJGNzLkRvbWFpbikiIH0gY2F0Y2gge30KdHJ5IHsgJGluZm8uc2VyaWFsZSA9ICIkKChHZXQtQ2ltSW5zdGFuY2UgV2luMzJfQklPUykuU2VyaWFsTnVtYmVyKSIgfSBjYXRjaCB7fQp0cnkgeyAkb3MgPSBHZXQtQ2ltSW5zdGFuY2UgV2luMzJfT3BlcmF0aW5nU3lzdGVtOyAkaW5mby5zaXN0ZW1hID0gIiQoJG9zLkNhcHRpb24pIjsgJGluZm8udmVyc2lvbmUgPSAiJCgkb3MuVmVyc2lvbikgYnVpbGQgJCgkb3MuQnVpbGROdW1iZXIpIgogICAgICAkaW5mby5pbnN0YWxsYXRvID0gJG9zLkluc3RhbGxEYXRlLlRvU3RyaW5nKCdkZC9NTS95eXl5Jyk7ICRpbmZvLmF2dmlvID0gJG9zLkxhc3RCb290VXBUaW1lLlRvU3RyaW5nKCdkZC9NTS95eXl5IEhIOm1tJykgfSBjYXRjaCB7fQp0cnkgeyAkZHYgPSAoR2V0LUl0ZW1Qcm9wZXJ0eSAnSEtMTTpcU09GVFdBUkVcTWljcm9zb2Z0XFdpbmRvd3MgTlRcQ3VycmVudFZlcnNpb24nKS5EaXNwbGF5VmVyc2lvbjsgaWYgKCRkdikgeyAkaW5mby52ZXJzaW9uZSA9ICIkZHYgKCQoJGluZm8udmVyc2lvbmUpKSIgfSB9IGNhdGNoIHt9CnRyeSB7ICRpbmZvLmNwdSA9ICIkKChHZXQtQ2ltSW5zdGFuY2UgV2luMzJfUHJvY2Vzc29yIHwgU2VsZWN0LU9iamVjdCAtRmlyc3QgMSkuTmFtZSkiLlRyaW0oKSB9IGNhdGNoIHt9CnRyeSB7ICRpbmZvLmRpc2NoaSA9IChAKEdldC1DaW1JbnN0YW5jZSBXaW4zMl9Mb2dpY2FsRGlzayAtRmlsdGVyICJEcml2ZVR5cGU9MyIgfCBGb3JFYWNoLU9iamVjdCB7ICIkKCRfLkRldmljZUlEKSAkKFttYXRoXTo6Um91bmQoJF8uRnJlZVNwYWNlLzFHQikpIEdCIGxpYmVyaSBzdSAkKFttYXRoXTo6Um91bmQoJF8uU2l6ZS8xR0IpKSBHQiIgfSkgLWpvaW4gJzsgJykgfSBjYXRjaCB7fQokc3RhdG9MaWMgPSBAKCdub24gYXR0aXZhdG8nLCAnYXR0aXZhdG8nLCAncGVyaW9kbyBkaSBwcm92YScsICdwZXJpb2RvIGRpIHRvbGxlcmFuemEnLCAnbm9uIG9yaWdpbmFsZScsICdkYSBhdHRpdmFyZScsICd0b2xsZXJhbnphIGVzdGVzYScpCnRyeSB7CiAgJGxpYyA9IEAoR2V0LUNpbUluc3RhbmNlIFNvZnR3YXJlTGljZW5zaW5nUHJvZHVjdCAtRmlsdGVyICJQYXJ0aWFsUHJvZHVjdEtleSBJUyBOT1QgTlVMTCIpCiAgJHcgPSAkbGljIHwgV2hlcmUtT2JqZWN0IHsgJF8uQXBwbGljYXRpb25JRCAtZXEgJzU1YzkyNzM0LWQ2ODItNGQ3MS05ODNlLWQ2ZWMzZjE2MDU5ZicgfSB8IFNlbGVjdC1PYmplY3QgLUZpcnN0IDEKICBpZiAoJHcpIHsgJGluZm8ubGljZW56YV93aW5kb3dzID0gIiQoJHN0YXRvTGljW1tpbnRdJHcuTGljZW5zZVN0YXR1c10pIMK3ICQoKCR3LkRlc2NyaXB0aW9uIC1zcGxpdCAnLCcpWzFdKSDCtyBjaGlhdmUg4oCmJCgkdy5QYXJ0aWFsUHJvZHVjdEtleSkiLlRyaW0oKSB9CiAgJG8gPSBAKCRsaWMgfCBXaGVyZS1PYmplY3QgeyAkXy5BcHBsaWNhdGlvbklEIC1lcSAnMGZmMWNlMTUtYTk4OS00NzlkLWFmNDYtZjI3NWM2MzcwNjYzJyB9IHwgRm9yRWFjaC1PYmplY3QgeyAiJCgoJF8uTmFtZSAtc3BsaXQgJywnKVswXSk6ICQoJHN0YXRvTGljW1tpbnRdJF8uTGljZW5zZVN0YXR1c10pIMK3IGNoaWF2ZSDigKYkKCRfLlBhcnRpYWxQcm9kdWN0S2V5KSIgfSkKICBpZiAoJG8uQ291bnQpIHsgJGluZm8ubGljZW56YV9vZmZpY2UgPSAoJG8gLWpvaW4gJzsgJykgfQp9IGNhdGNoIHt9CnRyeSB7ICRjMnIgPSBHZXQtSXRlbVByb3BlcnR5ICdIS0xNOlxTT0ZUV0FSRVxNaWNyb3NvZnRcT2ZmaWNlXENsaWNrVG9SdW5cQ29uZmlndXJhdGlvbicgLUVycm9yQWN0aW9uIFN0b3AKICAgICAgJGluZm8ub2ZmaWNlID0gIiQoJGMyci5Qcm9kdWN0UmVsZWFzZUlkcykgJCgkYzJyLlZlcnNpb25Ub1JlcG9ydCkiLlRyaW0oKSB9IGNhdGNoIHt9CnRyeSB7ICRhdiA9IEAoR2V0LUNpbUluc3RhbmNlIC1OYW1lc3BhY2Ugcm9vdC9TZWN1cml0eUNlbnRlcjIgLUNsYXNzTmFtZSBBbnRpVmlydXNQcm9kdWN0IC1FcnJvckFjdGlvbiBTdG9wIHwgRm9yRWFjaC1PYmplY3QgeyAkXy5kaXNwbGF5TmFtZSB9KTsgaWYgKCRhdi5Db3VudCkgeyAkaW5mby5hbnRpdmlydXMgPSAoJGF2IC1qb2luICcsICcpIH0gfSBjYXRjaCB7fQp0cnkgeyAkaGYgPSBHZXQtSG90Rml4IHwgV2hlcmUtT2JqZWN0IHsgJF8uSW5zdGFsbGVkT24gfSB8IFNvcnQtT2JqZWN0IEluc3RhbGxlZE9uIC1EZXNjZW5kaW5nIHwgU2VsZWN0LU9iamVjdCAtRmlyc3QgMTsgaWYgKCRoZikgeyAkaW5mby51bHRpbW9fYWdnaW9ybmFtZW50byA9ICIkKCRoZi5Ib3RGaXhJRCkgZGVsICQoJGhmLkluc3RhbGxlZE9uLlRvU3RyaW5nKCdkZC9NTS95eXl5JykpIiB9IH0gY2F0Y2gge30KdHJ5IHsgJGluZm8uaXAgPSAoQChHZXQtTmV0SVBBZGRyZXNzIC1BZGRyZXNzRmFtaWx5IElQdjQgLUVycm9yQWN0aW9uIFN0b3AgfCBXaGVyZS1PYmplY3QgeyAkXy5JUEFkZHJlc3MgLW5vdGxpa2UgJzEyNy4qJyAtYW5kICRfLklQQWRkcmVzcyAtbm90bGlrZSAnMTY5LjI1NC4qJyB9IHwgRm9yRWFjaC1PYmplY3QgeyAkXy5JUEFkZHJlc3MgfSkgLWpvaW4gJywgJykgfSBjYXRjaCB7fQoKIyBpbiBwaXUnIHJpc3BldHRvIGFsIGNvbWFuZG86IHN0YXRvIGRlbGwnYW50aXZpcnVzLCBhZ2dpb3JuYW1lbnRpIG1hbmNhbnRpLCBCaXRMb2NrZXIsIGFtbWluaXN0cmF0b3JpLCBwcm9ncmFtbWkKdHJ5IHsKICAkc3QgPSBAKEdldC1DaW1JbnN0YW5jZSAtTmFtZXNwYWNlIHJvb3QvU2VjdXJpdHlDZW50ZXIyIC1DbGFzc05hbWUgQW50aVZpcnVzUHJvZHVjdCAtRXJyb3JBY3Rpb24gU3RvcCB8IEZvckVhY2gtT2JqZWN0IHsKICAgICRoID0gJ3swOng2fScgLWYgW2ludF0kXy5wcm9kdWN0U3RhdGUKICAgICRvbiA9IEAoJzEwJywgJzExJykgLWNvbnRhaW5zICRoLlN1YnN0cmluZygyLCAyKTsgJGFnZyA9ICRoLlN1YnN0cmluZyg0LCAyKSAtZXEgJzAwJwogICAgIiQoJF8uZGlzcGxheU5hbWUpOiAiICsgJChpZiAoLW5vdCAkb24pIHsgJ3NwZW50bycgfSBlbHNlaWYgKC1ub3QgJGFnZykgeyAnbm9uIGFnZ2lvcm5hdG8nIH0gZWxzZSB7ICdhdHRpdm8gZSBhZ2dpb3JuYXRvJyB9KSB9KQogIGlmICgkc3QuQ291bnQpIHsKICAgIGlmICgkc3QgLW1hdGNoICdhdHRpdm8gZSBhZ2dpb3JuYXRvJykgeyAkaW5mby5hbnRpdmlydXNfc3RhdG8gPSAiYXR0aXZvIGUgYWdnaW9ybmF0byAoIiArICgkc3QgLWpvaW4gJzsgJykgKyAiKSIgfQogICAgZWxzZWlmICgkc3QgLW1hdGNoICdub24gYWdnaW9ybmF0bycpIHsgJGluZm8uYW50aXZpcnVzX3N0YXRvID0gIm5vbiBhZ2dpb3JuYXRvICgiICsgKCRzdCAtam9pbiAnOyAnKSArICIpIiB9CiAgICBlbHNlIHsgJGluZm8uYW50aXZpcnVzX3N0YXRvID0gInNwZW50byAoIiArICgkc3QgLWpvaW4gJzsgJykgKyAiKSIgfQogIH0KfSBjYXRjaCB7fQp0cnkgewogICRyaWNlcmNhID0gKE5ldy1PYmplY3QgLUNvbU9iamVjdCBNaWNyb3NvZnQuVXBkYXRlLlNlc3Npb24pLkNyZWF0ZVVwZGF0ZVNlYXJjaGVyKCkuU2VhcmNoKCJJc0luc3RhbGxlZD0wIGFuZCBJc0hpZGRlbj0wIGFuZCBUeXBlPSdTb2Z0d2FyZSciKQogICRuID0gJHJpY2VyY2EuVXBkYXRlcy5Db3VudDsgJHRpdCA9IEAoKQogIGZvciAoJGkgPSAwOyAkaSAtbHQgW21hdGhdOjpNaW4oJG4sIDUpOyAkaSsrKSB7ICR0aXQgKz0gJHJpY2VyY2EuVXBkYXRlcy5JdGVtKCRpKS5UaXRsZSB9CiAgJGluZm8uYWdnaW9ybmFtZW50aV9tYW5jYW50aSA9ICQoaWYgKCRuKSB7ICIkKCRuKTogIiArICgkdGl0IC1qb2luICc7ICcpIH0gZWxzZSB7ICJuZXNzdW5vIiB9KQp9IGNhdGNoIHt9CnRyeSB7CiAgJGJsID0gQChHZXQtQ2ltSW5zdGFuY2UgLU5hbWVzcGFjZSByb290L2NpbXYyL1NlY3VyaXR5L01pY3Jvc29mdFZvbHVtZUVuY3J5cHRpb24gLUNsYXNzTmFtZSBXaW4zMl9FbmNyeXB0YWJsZVZvbHVtZSAtRXJyb3JBY3Rpb24gU3RvcCB8IFdoZXJlLU9iamVjdCB7ICRfLkRyaXZlTGV0dGVyIH0gfCBGb3JFYWNoLU9iamVjdCB7ICIkKCRfLkRyaXZlTGV0dGVyKSAiICsgJChpZiAoJF8uUHJvdGVjdGlvblN0YXR1cyAtZXEgMSkgeyAnY2lmcmF0bycgfSBlbHNlIHsgJ25vbiBjaWZyYXRvJyB9KSB9KQogIGlmICgkYmwuQ291bnQpIHsgJGluZm8uYml0bG9ja2VyID0gKCRibCAtam9pbiAnOyAnKSB9Cn0gY2F0Y2gge30KdHJ5IHsgJGluZm8uYWRtaW5fbG9jYWxpID0gKEAoR2V0LUxvY2FsR3JvdXBNZW1iZXIgLVNJRCAnUy0xLTUtMzItNTQ0JyAtRXJyb3JBY3Rpb24gU3RvcCB8IEZvckVhY2gtT2JqZWN0IHsgJF8uTmFtZSB9KSAtam9pbiAnLCAnKSB9IGNhdGNoIHsKICB0cnkgewogICAgJGcgPSAoTmV3LU9iamVjdCBTZWN1cml0eS5QcmluY2lwYWwuU2VjdXJpdHlJZGVudGlmaWVyICdTLTEtNS0zMi01NDQnKS5UcmFuc2xhdGUoW1NlY3VyaXR5LlByaW5jaXBhbC5OVEFjY291bnRdKS5WYWx1ZS5TcGxpdCgnXCcpWy0xXQogICAgJGluZm8uYWRtaW5fbG9jYWxpID0gKEAoKFtBRFNJXSJXaW5OVDovLy4vJGcsZ3JvdXAiKS5wc2Jhc2UuSW52b2tlKCdNZW1iZXJzJykgfCBGb3JFYWNoLU9iamVjdCB7ICRfLkdldFR5cGUoKS5JbnZva2VNZW1iZXIoJ05hbWUnLCAnR2V0UHJvcGVydHknLCAkbnVsbCwgJF8sICRudWxsKSB9KSAtam9pbiAnLCAnKQogIH0gY2F0Y2gge30KfQokcHJvZyA9IEAoKQpmb3JlYWNoICgkY2hpYXZlIGluIEAoJ0hLTE06XFNPRlRXQVJFXE1pY3Jvc29mdFxXaW5kb3dzXEN1cnJlbnRWZXJzaW9uXFVuaW5zdGFsbFwqJywgJ0hLTE06XFNPRlRXQVJFXFdPVzY0MzJOb2RlXE1pY3Jvc29mdFxXaW5kb3dzXEN1cnJlbnRWZXJzaW9uXFVuaW5zdGFsbFwqJykpIHsKICAkcHJvZyArPSBAKEdldC1JdGVtUHJvcGVydHkgJGNoaWF2ZSAtRXJyb3JBY3Rpb24gU2lsZW50bHlDb250aW51ZSB8IFdoZXJlLU9iamVjdCB7ICRfLkRpc3BsYXlOYW1lIC1hbmQgLW5vdCAkXy5TeXN0ZW1Db21wb25lbnQgLWFuZCAtbm90ICRfLlBhcmVudEtleU5hbWUgfSB8IEZvckVhY2gtT2JqZWN0IHsgKCIkKCRfLkRpc3BsYXlOYW1lKSAkKCRfLkRpc3BsYXlWZXJzaW9uKSIpLlRyaW0oKSB9KQp9CiRwcm9nID0gQCgkcHJvZyB8IFNvcnQtT2JqZWN0IC1VbmlxdWUgfCBTZWxlY3QtT2JqZWN0IC1GaXJzdCA1MDApCmZ1bmN0aW9uIE1hbmRhKCRjb3JwbykgewogICRqID0gJGNvcnBvIHwgQ29udmVydFRvLUpzb24gLURlcHRoIDQgLUNvbXByZXNzCiAgcmV0dXJuIEludm9rZS1SZXN0TWV0aG9kIC1NZXRob2QgUG9zdCAtVXJpICIkbWFzdGVyL2FwaS9wYy9naXJvIiAtQ29udGVudFR5cGUgImFwcGxpY2F0aW9uL2pzb247IGNoYXJzZXQ9dXRmLTgiIC1Cb2R5IChbVGV4dC5FbmNvZGluZ106OlVURjguR2V0Qnl0ZXMoJGopKSAtVGltZW91dFNlYyAxMjAKfQokY29ycG8gPSBAeyBzZWRlID0gJHNlZGU7IGdpcm8gPSAkZ2lyb1ZlcjsgaWQgPSAkaWQ7IHNlZ3JldG8gPSAkc2VnOyBzaXN0ZW1hID0gJ3dpbmRvd3MnOyB2ZXJzaW9uZSA9ICR2ZXJSRDsgZm9ybWF0byA9ICQoaWYgKCRtc2kpIHsgJ21zaScgfSBlbHNlIHsgJ2V4ZScgfSk7IHByb2dyYW1tYSA9ICQoaWYgKCRjb25NYXJjaGlvKSB7ICdGYXN0bWVkaWFBc3Npc3RlbnphJyB9IGVsc2UgeyAnUnVzdERlc2snIH0pOyByZWxlYXNlID0gJHJlbEZtOyBpbmZvID0gJGluZm87IHByb2dyYW1taSA9ICRwcm9nIH0KIyBsYXZvcm8gOTA6IGNvbCByaXBpZWdvIGxhIGNvbnNvbGUgcmljZXZlIGlsIG1vdGl2byAocmlnYSBpbiDCq0luc3RhbGxhemlvbmkgbm9uIHJpdXNjaXRlwrspIGUgbGEgcGFzc3dvcmQgbnVvdmEgZGkgUnVzdERlc2s7IHNlIFJ1c3REZXNrCiMgbm9uIGMnZXJhIGNoaWVkZSB2ZXJzaW9uZSBlIGltcHJvbnRlIHBlciBpbnN0YWxsYXJsbyAocmlzcG9zdGEgwqt1ZmZpY2lhbGXCuykKaWYgKCRtb3Rpdm9SaXBpZWdvKSB7ICRjb3Jwby5yaXBpZWdvID0gQHsgbW90aXZvID0gJG1vdGl2b1JpcGllZ287IHBhc3N3b3JkID0gJHB3TnVvdmEgfSB9IGVsc2VpZiAoJHJpcGllZ28pIHsgJGNvcnBvLnVmZmljaWFsZSA9ICR0cnVlIH0KdHJ5IHsKICAkcmlzcCA9IE1hbmRhICRjb3Jwbwp9IGNhdGNoIHsgU2NyaXZpICJjb25zb2xlIG5vbiByYWdnaXVuZ2liaWxlIG8gcmljaGllc3RhIHJpZml1dGF0YTogJCgkXy5FeGNlcHRpb24uTWVzc2FnZSkgJCgkXy5FcnJvckRldGFpbHMuTWVzc2FnZSkiOyByZXR1cm4gfQppZiAoJHJpcGllZ28gLWFuZCAtbm90ICRtb3Rpdm9SaXBpZWdvKSB7CiAgIyBSdXN0RGVzayBub24gYydlcmEgKHBhc3NhZ2dpbyBmYXR0byBwcmltYSBkZWwgbGF2b3JvIDkwLCBvIGdpYScgdG9sdG8pOiBzaSBpbnN0YWxsYSBjb24gdmVyc2lvbmUgZSBpbXByb250ZSBkZWxsYSBjb25zb2xlCiAgJG1vdGl2b1JpcGllZ28gPSBSaXBpZWdvICRyaXBpZWdvICRyaXNwLnVmZmljaWFsZQogIHRyeSB7IE1hbmRhIEB7IHNlZGUgPSAkc2VkZTsgZ2lybyA9ICRnaXJvVmVyOyBpZCA9ICRpZDsgc2VncmV0byA9ICRzZWc7IHNpc3RlbWEgPSAnd2luZG93cyc7IHZlcnNpb25lID0gKFZlcnNpb25lUkQpOyBwcm9ncmFtbWEgPSAnUnVzdERlc2snOyByaXBpZWdvID0gQHsgbW90aXZvID0gJG1vdGl2b1JpcGllZ287IHBhc3N3b3JkID0gJHB3TnVvdmEgfSB9IHwgT3V0LU51bGwgfSBjYXRjaCB7IFNjcml2aSAiY29uc29sZSBub24gcmFnZ2l1bmdpYmlsZSBkb3BvIGlsIHJpcGllZ286ICQoJF8uRXhjZXB0aW9uLk1lc3NhZ2UpIiB9Cn0KaWYgKCRyaXBpZWdvKSB7IFNjcml2aSAicmlwaWVnbyBzdSBSdXN0RGVzazogJG1vdGl2b1JpcGllZ28iOyByZXR1cm4gfQojIGxhdm9ybyA4NDogc2NyaXB0IG51b3ZvIHBlciBpbCBwcm9zc2ltbyBnaXJvLiBTb2xvIGRhbGxlIHJlbGVhc2UgZ2lyby12TiBkZWwgbm9zdHJvIEdpdEh1YiAoaW5kaXJpenpvIHNjcml0dG8gcXVpKSwgc29sbyBjb24KIyBsJ2ltcHJvbnRhIGNoZSBkaWNlIGxhIGNvbnNvbGUsIG1haSB1bmEgdmVyc2lvbmUgcGl1JyB2ZWNjaGlhOyBzaSBzb3N0aXR1aXNjZSBkb3BvIGlsIGNvbnRyb2xsbywgbWFpIGRlbnRybyB1biBjb2xsZWdhbWVudG8KdHJ5IHsKICAkc3IgPSAiJCgkcmlzcC5zY3JpcHQucmVsZWFzZSkiOyAkc3MgPSAiJCgkcmlzcC5zY3JpcHQuc2hhMjU2KSIKICBpZiAoJHNyIC1jbWF0Y2ggJ15naXJvLXYoWzAtOV17MSw0fSlceicgLWFuZCBbaW50XSRtYXRjaGVzWzFdIC1ndCAkZ2lyb1ZlciAtYW5kICRzcyAtY21hdGNoICdeWzAtOWEtZkEtRl17NjR9XHonKSB7CiAgICAkbWUgPSBKb2luLVBhdGggJGRpciAiZ2lyby5wczEiCiAgICAkbnVvdm8gPSBKb2luLVBhdGggJGRpciAiZ2lyby5wczEubnVvdm8iCiAgICBpZiAoKENvbGxlZ2F0byAkZGlyKSAtb3IgKENvbGxlZ2F0byAkbWUpKSB7IHRocm93ICJjYXJ0ZWxsYSBvIHNjcmlwdCBjb2xsZWdhdGkgYWx0cm92ZSIgfQogICAgaWYgKC1ub3QgKFRlc3QtUGF0aCAtTGl0ZXJhbFBhdGggJGdqRmlsZSkpIHsgdGhyb3cgIm1hbmNhIGdpcm8uanNvbjogbG8gc2NyaXB0IG51b3ZvIG5vbiBzYXByZWJiZSBhIGNoZSBjb25zb2xlIHBhcmxhcmUiIH0KICAgIFJlbW92ZS1JdGVtIC1MaXRlcmFsUGF0aCAkbnVvdm8gLUZvcmNlIC1FcnJvckFjdGlvbiBTaWxlbnRseUNvbnRpbnVlCiAgICBJbnZva2UtV2ViUmVxdWVzdCAtVXJpICJodHRwczovL2dpdGh1Yi5jb20vU2ltb25lQ2FsYW1pdGEyMC9mYXN0bWVkaWEtY2xpZW50L3JlbGVhc2VzL2Rvd25sb2FkLyRzci9naXJvLnBzMSIgLU91dEZpbGUgJG51b3ZvIC1Vc2VCYXNpY1BhcnNpbmcgLVRpbWVvdXRTZWMgMTIwCiAgICBpZiAoKEdldC1GaWxlSGFzaCAtTGl0ZXJhbFBhdGggJG51b3ZvIC1BbGdvcml0aG0gU0hBMjU2KS5IYXNoIC1uZSAkc3MuVG9VcHBlcigpKSB7IFJlbW92ZS1JdGVtIC1MaXRlcmFsUGF0aCAkbnVvdm8gLUZvcmNlIC1FcnJvckFjdGlvbiBTaWxlbnRseUNvbnRpbnVlOyB0aHJvdyAiaW1wcm9udGEgZGl2ZXJzYSIgfQogICAgTW92ZS1JdGVtIC1MaXRlcmFsUGF0aCAkbnVvdm8gLURlc3RpbmF0aW9uICRtZSAtRm9yY2UKICAgIFNjcml2aSAic2NyaXB0IGRlbCBjb250cm9sbG8gYWdnaW9ybmF0byBhICRzciAodmFsZSBkYWwgcHJvc3NpbW8gZ2lybykiCiAgfQp9IGNhdGNoIHsgU2NyaXZpICJzY3JpcHQgZGVsIGNvbnRyb2xsbyBub24gYWdnaW9ybmF0bzogJCgkXy5FeGNlcHRpb24uTWVzc2FnZSkiIH0KJHYgPSAiJCgkcmlzcC52ZXJzaW9uZSkiCmlmICgkY29uTWFyY2hpbykgewogICMgbGF2b3JvIDgzOiBhZ2dpb3JuYW1lbnRvIGRpIEZhc3RtZWRpYUFzc2lzdGVuemEuIE1haSBsYSB2ZXJzaW9uZSBkaSBSdXN0RGVzayBxdWk6IGlsIFBDIHJlc3RhIEZhc3RtZWRpYUFzc2lzdGVuemEKICAkcmVsID0gIiQoJHJpc3AubWFyY2hpby5yZWxlYXNlKSIKICBpZiAoLW5vdCAkcmVsKSB7IFNjcml2aSAiZGF0aSBtYW5kYXRpIChGYXN0bWVkaWFBc3Npc3RlbnphICR2ZXJSRCAkcmVsRm0pIjsgcmV0dXJuIH0KICBmdW5jdGlvbiBFc2l0b0ZtKCRzdGF0bywgJGRldCkgewogICAgU2NyaXZpICJhZ2dpb3JuYW1lbnRvIGRpIEZhc3RtZWRpYUFzc2lzdGVuemEgYSAkKCRyZWwpOiAkc3RhdG8gJGRldCIKICAgIHRyeSB7IE1hbmRhIEB7IHNlZGUgPSAkc2VkZTsgZ2lybyA9ICRnaXJvVmVyOyBpZCA9ICRpZDsgc2VncmV0byA9ICRzZWc7IHNpc3RlbWEgPSAnd2luZG93cyc7IHZlcnNpb25lID0gKFZlcnNpb25lUkQpOyBwcm9ncmFtbWEgPSAnRmFzdG1lZGlhQXNzaXN0ZW56YSc7IHJlbGVhc2UgPSAoTGVnZ2lSZWxlYXNlKTsgZXNpdG8gPSBAeyBzdGF0byA9ICRzdGF0bzsgdmVyc2lvbmUgPSAkcmVsOyBkZXR0YWdsaW8gPSAiJGRldCIgfSB9IHwgT3V0LU51bGwgfSBjYXRjaCB7fQogIH0KICAkbnVvdmEgPSBWZXJzaW9uZVJlbCAkcmVsCiAgaWYgKC1ub3QgJG51b3ZhKSB7ICRyZWwgPSAiIjsgRXNpdG9GbSAnZXJyb3JlJyAncmVsZWFzZSBub24gdmFsaWRhJzsgcmV0dXJuIH0KICAkYmFzZSA9ICJ7MH0uezF9LnsyfSIgLWYgJG51b3ZhLk1ham9yLCAkbnVvdmEuTWlub3IsICRudW92YS5CdWlsZAogICRwcmltYSA9IFZlcnNpb25lUmVsICRyZWxGbQogICMgbWFpIGluZGlldHJvOiBjb24gbGEgcmVsZWFzZSBpbnN0YWxsYXRhIG5vdGEgc2kgY29uZnJvbnRhIHR1dHRvOyBzZSBub24gZScgbm90YSwgc29sbyBzZSBSdXN0RGVzayBkZW50cm8gZScgcGl1JyBudW92bwogIGlmICgkcHJpbWEpIHsgaWYgKCRudW92YSAtbGUgJHByaW1hKSB7IFNjcml2aSAicmVsZWFzZSAkcmVsIG5vbiBwaXUnIG51b3ZhIGRpICQoJHJlbEZtKTogbmllbnRlIjsgcmV0dXJuIH0gfQogIGVsc2VpZiAoLW5vdCAkdmVyUkQgLW9yIFt2ZXJzaW9uXSRiYXNlIC1sZSBbdmVyc2lvbl0kdmVyUkQpIHsgU2NyaXZpICJyZWxlYXNlICQoJHJlbCk6IHF1ZWxsYSBpbnN0YWxsYXRhIG5vbiBlJyBub3RhIGUgUnVzdERlc2sgZGVudHJvICgkdmVyUkQpIG5vbiBlJyBwaXUnIHZlY2NoaW86IG5pZW50ZSI7IHJldHVybiB9CiAgdHJ5IHsKICAkY29ubiA9IEAoR2V0LUNpbUluc3RhbmNlIFdpbjMyX1Byb2Nlc3MgLUZpbHRlciAiTmFtZT0nRmFzdG1lZGlhQXNzaXN0ZW56YS5leGUnIiAtRXJyb3JBY3Rpb24gU2lsZW50bHlDb250aW51ZSB8IFdoZXJlLU9iamVjdCB7ICIkKCRfLkNvbW1hbmRMaW5lKSIgLW1hdGNoICctLShjbXxjb25uZWN0fGZpbGUtdHJhbnNmZXJ8cG9ydC1mb3J3YXJkfHJkcHx2aWV3LWNhbWVyYXx0ZXJtaW5hbClcYicgfSkKICBpZiAoJGNvbm4uQ291bnQpIHsgRXNpdG9GbSAncmltYW5kYXRvJyAnY29sbGVnYW1lbnRvIGluIGNvcnNvJzsgcmV0dXJuIH0KICAkYXR0ZXNvID0gIiQoJHJpc3AubWFyY2hpby5zaGEyNTYpIgogIGlmICgkYXR0ZXNvIC1jbm90bWF0Y2ggJ15bMC05YS1mQS1GXXs2NH1ceicpIHsgRXNpdG9GbSAnZXJyb3JlJyAnaW1wcm9udGEgZGkgRmFzdG1lZGlhQXNzaXN0ZW56YS5leGUgbWFuY2FudGUnOyByZXR1cm4gfQogICRhZ2cgPSBKb2luLVBhdGggJGRpciAiYWdnaW9ybmFtZW50byIKICBOZXctSXRlbSAtSXRlbVR5cGUgRGlyZWN0b3J5IC1Gb3JjZSAtUGF0aCAkYWdnIHwgT3V0LU51bGwKICAkZW52OlRFTVAgPSAkYWdnOyAkZW52OlRNUCA9ICRhZ2cgICAjIGNvbWUgcGVyIFJ1c3REZXNrOiBDOlxXaW5kb3dzXFRlbXAgbGEgc2NyaXZvbm8gYW5jaGUgZ2xpIHV0ZW50aQogICRmID0gSm9pbi1QYXRoICRhZ2cgIkZhc3RtZWRpYUFzc2lzdGVuemEtJHJlbC5leGUiCiAgUmVtb3ZlLUl0ZW0gLUxpdGVyYWxQYXRoICRmIC1Gb3JjZSAtRXJyb3JBY3Rpb24gU2lsZW50bHlDb250aW51ZQogIHRyeSB7IEludm9rZS1XZWJSZXF1ZXN0IC1VcmkgImh0dHBzOi8vZ2l0aHViLmNvbS9TaW1vbmVDYWxhbWl0YTIwL2Zhc3RtZWRpYS1jbGllbnQvcmVsZWFzZXMvZG93bmxvYWQvJHJlbC9GYXN0bWVkaWFBc3Npc3RlbnphLmV4ZSIgLU91dEZpbGUgJGYgLVVzZUJhc2ljUGFyc2luZyAtVGltZW91dFNlYyA2MDAgfSBjYXRjaCB7IEVzaXRvRm0gJ2Vycm9yZScgJ2Rvd25sb2FkIG5vbiByaXVzY2l0byc7IHJldHVybiB9CiAgaWYgKChHZXQtRmlsZUhhc2ggLUxpdGVyYWxQYXRoICRmIC1BbGdvcml0aG0gU0hBMjU2KS5IYXNoIC1uZSAkYXR0ZXNvLlRvVXBwZXIoKSkgeyBSZW1vdmUtSXRlbSAtTGl0ZXJhbFBhdGggJGYgLUZvcmNlIC1FcnJvckFjdGlvbiBTaWxlbnRseUNvbnRpbnVlOyBFc2l0b0ZtICdlcnJvcmUnICdpbCBmaWxlIHNjYXJpY2F0byBub24gY29ycmlzcG9uZGUgYWxsIGltcHJvbnRhJzsgcmV0dXJuIH0KICAkb3JtYSA9IHsgdHJ5IHsgJGkgPSBHZXQtSXRlbSAtTGl0ZXJhbFBhdGggJGZtIC1FcnJvckFjdGlvbiBTdG9wOyAiJCgkaS5MYXN0V3JpdGVUaW1lVXRjLlRpY2tzKS8kKCRpLkxlbmd0aCkiIH0gY2F0Y2ggeyAiIiB9IH0KICAkb3JtYVByaW1hID0gJiAkb3JtYQogIFNjcml2aSAiaW5zdGFsbG8gRmFzdG1lZGlhQXNzaXN0ZW56YSAkcmVsIChpbXByb250YSBjb250cm9sbGF0YSkiCiAgIyBjb21lIGlsIGNvbWFuZG86ICItLXNpbGVudC1pbnN0YWxsIiB0aWVuZSBJRCwgY2hpYXZlLCBzZXJ2ZXIgZSBwYXNzd29yZCAoY29uZmlndXJhemlvbmUgZGVsIHNlcnZpemlvKTsgbmllbnRlIC1XYWl0LAogICMgc2kgYXNwZXR0YSBjaGUgbm9uIHJlc3RpIG5lc3N1biBwcm9jZXNzbyAiLS1zaWxlbnQtaW5zdGFsbCIgKGFsIG1hc3NpbW8gMTAgbWludXRpKQogICRwciA9IFN0YXJ0LVByb2Nlc3MgLUZpbGVQYXRoICRmIC1Bcmd1bWVudExpc3QgIi0tc2lsZW50LWluc3RhbGwiIC1QYXNzVGhydQogIGZvciAoJGkgPSAwOyAkaSAtbHQgMzAwOyAkaSsrKSB7CiAgICBTdGFydC1TbGVlcCAtU2Vjb25kcyAyCiAgICBpZiAoLW5vdCAkcHIuSGFzRXhpdGVkKSB7IGNvbnRpbnVlIH0KICAgIGlmICgtbm90IEAoR2V0LUNpbUluc3RhbmNlIFdpbjMyX1Byb2Nlc3MgLUZpbHRlciAiTmFtZSBMSUtFICdGYXN0bWVkaWFBc3Npc3RlbnphJSciIC1FcnJvckFjdGlvbiBTaWxlbnRseUNvbnRpbnVlIHwgV2hlcmUtT2JqZWN0IHsgIiQoJF8uQ29tbWFuZExpbmUpIiAtbWF0Y2ggJy0tc2lsZW50LWluc3RhbGwnIH0pLkNvdW50KSB7IGJyZWFrIH0KICB9CiAgZm9yICgkaSA9IDA7ICRpIC1sdCAzMCAtYW5kIC1ub3QgKChWZXJzaW9uZVJEKSAtZXEgJGJhc2UgLWFuZCAoR2V0LVNlcnZpY2UgLU5hbWUgRmFzdG1lZGlhQXNzaXN0ZW56YSAtRXJyb3JBY3Rpb24gU2lsZW50bHlDb250aW51ZSkpOyAkaSsrKSB7IFN0YXJ0LVNsZWVwIC1TZWNvbmRzIDIgfQogIFN0YXJ0LVNsZWVwIC1TZWNvbmRzIDUKICB0cnkgeyBTdGFydC1TZXJ2aWNlIC1OYW1lIEZhc3RtZWRpYUFzc2lzdGVuemEgLUVycm9yQWN0aW9uIFNpbGVudGx5Q29udGludWUgfSBjYXRjaCB7fQogIFJlbW92ZS1JdGVtIC1MaXRlcmFsUGF0aCAkZiAtRm9yY2UgLUVycm9yQWN0aW9uIFNpbGVudGx5Q29udGludWUKICAkaWQyID0gIiIKICBmb3IgKCRpID0gMDsgJGkgLWx0IDEwIC1hbmQgLW5vdCAkaWQyOyAkaSsrKSB7ICRpZDIgPSAoTGFuY2lhICRmbSAnLS1nZXQtaWQnKSAtcmVwbGFjZSAnW14wLTldJywgJyc7IGlmICgtbm90ICRpZDIpIHsgU3RhcnQtU2xlZXAgLVNlY29uZHMgMyB9IH0KICAkb3JtYURvcG8gPSAmICRvcm1hCiAgaWYgKChWZXJzaW9uZVJEKSAtZXEgJGJhc2UgLWFuZCAkb3JtYURvcG8gLWFuZCAkb3JtYURvcG8gLW5lICRvcm1hUHJpbWEpIHsKICAgICMgaW5zdGFsbGF0bzogaWwgc2Vnbm8gc2kgcmlzY3JpdmUgZGEgemVybyAobWFpIGRlbnRybyB1biBmaWxlIGNvbGxlZ2F0byksIHNvbG8gaW4gdW5hIGNhcnRlbGxhIGRpIFNZU1RFTSBvIEFkbWluaXN0cmF0b3JzCiAgICAkY2FydCA9IFNwbGl0LVBhdGggLVBhcmVudCAkc2Vnbm9SZWwKICAgIGlmIChGaWRhdGEgJGNhcnQpIHsKICAgICAgdHJ5IHsgW0lPLkZpbGVdOjpEZWxldGUoJHNlZ25vUmVsKTsgW0lPLkZpbGVdOjpXcml0ZUFsbFRleHQoJHNlZ25vUmVsLCAkcmVsKSB9IGNhdGNoIHsgU2NyaXZpICJzZWdubyBkZWxsYSByZWxlYXNlIG5vbiBzY3JpdHRvOiAkKCRfLkV4Y2VwdGlvbi5NZXNzYWdlKSIgfQogICAgfSBlbHNlIHsgU2NyaXZpICJzZWdubyBkZWxsYSByZWxlYXNlIG5vbiBzY3JpdHRvOiBjYXJ0ZWxsYSAkY2FydCBtYW5jYW50ZSBvIG5vbiBkaSB1biBhbW1pbmlzdHJhdG9yZSIgfQogICAgaWYgKCRpZDIgLWFuZCAkaWQgLWFuZCAkaWQyIC1uZSAkaWQpIHsgRXNpdG9GbSAnZXJyb3JlJyAiYWdnaW9ybmF0byBtYSBsJ0lEIGUnIGNhbWJpYXRvICgkaWQgLT4gJGlkMikiIH0KICAgIGVsc2VpZiAoLW5vdCAkaWQyKSB7IEVzaXRvRm0gJ2Vycm9yZScgImFnZ2lvcm5hdG8gbWEgbCdJRCBub24gc2kgbGVnZ2UiIH0KICAgIGVsc2UgeyBFc2l0b0ZtICdvaycgImRhICQoaWYgKCRyZWxGbSkgeyAkcmVsRm0gfSBlbHNlIHsgJHZlclJEIH0pIiB9CiAgfSBlbHNlIHsgRXNpdG9GbSAnZXJyb3JlJyAiaW5zdGFsbGF6aW9uZSBub24gcml1c2NpdGEgKHZlcnNpb25lICQoVmVyc2lvbmVSRCksIGZpbGUgJChpZiAoJG9ybWFEb3BvIC1uZSAkb3JtYVByaW1hKSB7ICdjYW1iaWF0bycgfSBlbHNlIHsgJ25vbiBjYW1iaWF0bycgfSkpIiB9CiAgfSBjYXRjaCB7IEVzaXRvRm0gJ2Vycm9yZScgImVycm9yZSBpbXByZXZpc3RvOiAkKCRfLkV4Y2VwdGlvbi5NZXNzYWdlKSIgfQogICMgbGF2b3JvIDkwIChEZWNpc2lvbmUgOTkpOiBkb3BvIGwnYWdnaW9ybmFtZW50byBGYXN0bWVkaWFBc3Npc3RlbnphIGRldmUgZXNzZXJjaSBlIGdpcmFyZTsgc2Ugbm8gKGFudGl2aXJ1cykgUnVzdERlc2sgdWZmaWNpYWxlCiAgaWYgKC1ub3QgKChUZXN0LVBhdGggLUxpdGVyYWxQYXRoICRmbSkgLWFuZCAoR2lyYSAnRmFzdG1lZGlhQXNzaXN0ZW56YScpKSkgewogICAgJG0gPSBSaXBpZWdvICJkb3BvIGwnYWdnaW9ybmFtZW50byBhICRyZWwgRmFzdG1lZGlhQXNzaXN0ZW56YSAkKGlmIChUZXN0LVBhdGggLUxpdGVyYWxQYXRoICRmbSkgeyAnbm9uIHBhcnRlJyB9IGVsc2UgeyAnbm9uIGMnJ2UnJyBwaXUnIH0pIiAkcmlzcC51ZmZpY2lhbGUKICAgICR2ciA9ICIiOyB0cnkgeyAkdnIgPSAiJCgoR2V0LUl0ZW0gLUxpdGVyYWxQYXRoICRyZEV4ZSkuVmVyc2lvbkluZm8uUHJvZHVjdFZlcnNpb24pIiAtcmVwbGFjZSAnW14wLTkuXS4qJCcsICcnIH0gY2F0Y2gge30KICAgIHRyeSB7IE1hbmRhIEB7IHNlZGUgPSAkc2VkZTsgZ2lybyA9ICRnaXJvVmVyOyBpZCA9ICRpZDsgc2VncmV0byA9ICRzZWc7IHNpc3RlbWEgPSAnd2luZG93cyc7IHZlcnNpb25lID0gJHZyOyBwcm9ncmFtbWEgPSAnUnVzdERlc2snOyByaXBpZWdvID0gQHsgbW90aXZvID0gJG07IHBhc3N3b3JkID0gJHB3TnVvdmEgfSB9IHwgT3V0LU51bGwgfSBjYXRjaCB7IFNjcml2aSAiY29uc29sZSBub24gcmFnZ2l1bmdpYmlsZSBkb3BvIGlsIHJpcGllZ286ICQoJF8uRXhjZXB0aW9uLk1lc3NhZ2UpIiB9CiAgfQogIHJldHVybgp9CmlmICgtbm90ICR2KSB7IFNjcml2aSAiZGF0aSBtYW5kYXRpIChSdXN0RGVzayAkdmVyUkQpIjsgcmV0dXJuIH0KZnVuY3Rpb24gRXNpdG8oJHN0YXRvLCAkZGV0KSB7CiAgU2NyaXZpICJhZ2dpb3JuYW1lbnRvIGEgJCgkdik6ICRzdGF0byAkZGV0IgogIHRyeSB7IE1hbmRhIEB7IHNlZGUgPSAkc2VkZTsgZ2lybyA9ICRnaXJvVmVyOyBpZCA9ICRpZDsgc2VncmV0byA9ICRzZWc7IHNpc3RlbWEgPSAnd2luZG93cyc7IHZlcnNpb25lID0gKFZlcnNpb25lUkQpOyBlc2l0byA9IEB7IHN0YXRvID0gJHN0YXRvOyB2ZXJzaW9uZSA9ICR2OyBkZXR0YWdsaW8gPSAiJGRldCIgfSB9IHwgT3V0LU51bGwgfSBjYXRjaCB7fQp9CiMgc29sbyBjaWZyZSBBU0NJSSBlIG5pZW50ZSBhIGNhcG8gaW4gZm9uZG8gKGluIC5ORVQgXGQgYWNjZXR0YSBhbmNoZSBhbHRyZSBjaWZyZSBlICQgYWNjZXR0YSB1biBhIGNhcG8gZmluYWxlKQppZiAoJHYgLWNub3RtYXRjaCAnXlswLTldezEsM31cLlswLTldezEsM31cLlswLTldezEsM31ceicpIHsgJHYgPSAiIjsgRXNpdG8gJ2Vycm9yZScgJ3ZlcnNpb25lIG5vbiB2YWxpZGEnOyByZXR1cm4gfQppZiAoLW5vdCAkdmVyUkQpIHsgRXNpdG8gJ2Vycm9yZScgJ3ZlcnNpb25lIGluc3RhbGxhdGEgbm9uIGxldHRhJzsgcmV0dXJuIH0KaWYgKFt2ZXJzaW9uXSR2IC1sZSBbdmVyc2lvbl0kdmVyUkQpIHsgU2NyaXZpICJ2ZXJzaW9uZSAkdiBub24gcGl1JyBudW92YSBkaSAkKCR2ZXJSRCk6IG5pZW50ZSI7IHJldHVybiB9CnRyeSB7CiRjb25uID0gQChHZXQtQ2ltSW5zdGFuY2UgV2luMzJfUHJvY2VzcyAtRmlsdGVyICJOYW1lPSdydXN0ZGVzay5leGUnIiAtRXJyb3JBY3Rpb24gU2lsZW50bHlDb250aW51ZSB8IFdoZXJlLU9iamVjdCB7ICIkKCRfLkNvbW1hbmRMaW5lKSIgLW1hdGNoICctLShjbXxjb25uZWN0fGZpbGUtdHJhbnNmZXJ8cG9ydC1mb3J3YXJkfHJkcHx2aWV3LWNhbWVyYXx0ZXJtaW5hbClcYicgfSkKaWYgKCRjb25uLkNvdW50KSB7IEVzaXRvICdyaW1hbmRhdG8nICdjb2xsZWdhbWVudG8gaW4gY29yc28nOyByZXR1cm4gfQokbm9tZSA9ICQoaWYgKCRtc2kpIHsgInJ1c3RkZXNrLSR2LXg4Nl82NC5tc2kiIH0gZWxzZSB7ICJydXN0ZGVzay0kdi14ODZfNjQuZXhlIiB9KQokYXR0ZXNvID0gIiQoJHJpc3AuaW1wcm9udGUuJG5vbWUpIgppZiAoJGF0dGVzbyAtbm90bWF0Y2ggJ15bMC05YS1mQS1GXXs2NH0kJykgeyBFc2l0byAnZXJyb3JlJyAiaW1wcm9udGEgZGkgJG5vbWUgbWFuY2FudGUiOyByZXR1cm4gfQokYWdnID0gSm9pbi1QYXRoICRkaXIgImFnZ2lvcm5hbWVudG8iCk5ldy1JdGVtIC1JdGVtVHlwZSBEaXJlY3RvcnkgLUZvcmNlIC1QYXRoICRhZ2cgfCBPdXQtTnVsbAokZW52OlRFTVAgPSAkYWdnOyAkZW52OlRNUCA9ICRhZ2cgICAjIGxhdm9ybyA2OCwgcHJlY2F1emlvbmU6IEM6XFdpbmRvd3NcVGVtcCBsYSBzY3Jpdm9ubyBhbmNoZSBnbGkgdXRlbnRpCiRmID0gSm9pbi1QYXRoICRhZ2cgJG5vbWUKUmVtb3ZlLUl0ZW0gLUxpdGVyYWxQYXRoICRmIC1Gb3JjZSAtRXJyb3JBY3Rpb24gU2lsZW50bHlDb250aW51ZQp0cnkgeyBJbnZva2UtV2ViUmVxdWVzdCAtVXJpICJodHRwczovL2dpdGh1Yi5jb20vcnVzdGRlc2svcnVzdGRlc2svcmVsZWFzZXMvZG93bmxvYWQvJHYvJG5vbWUiIC1PdXRGaWxlICRmIC1Vc2VCYXNpY1BhcnNpbmcgLVRpbWVvdXRTZWMgNjAwIH0gY2F0Y2ggeyBFc2l0byAnZXJyb3JlJyAnZG93bmxvYWQgbm9uIHJpdXNjaXRvJzsgcmV0dXJuIH0KaWYgKChHZXQtRmlsZUhhc2ggLUxpdGVyYWxQYXRoICRmIC1BbGdvcml0aG0gU0hBMjU2KS5IYXNoIC1uZSAkYXR0ZXNvLlRvVXBwZXIoKSkgeyBSZW1vdmUtSXRlbSAtTGl0ZXJhbFBhdGggJGYgLUZvcmNlIC1FcnJvckFjdGlvbiBTaWxlbnRseUNvbnRpbnVlOyBFc2l0byAnZXJyb3JlJyAnaWwgZmlsZSBzY2FyaWNhdG8gbm9uIGNvcnJpc3BvbmRlIGFsbCBpbXByb250YSc7IHJldHVybiB9CiRmaXJtYSA9IEdldC1BdXRoZW50aWNvZGVTaWduYXR1cmUgLUxpdGVyYWxQYXRoICRmCmlmICgkZmlybWEuU3RhdHVzIC1uZSAnVmFsaWQnKSB7IFJlbW92ZS1JdGVtIC1MaXRlcmFsUGF0aCAkZiAtRm9yY2UgLUVycm9yQWN0aW9uIFNpbGVudGx5Q29udGludWU7IEVzaXRvICdlcnJvcmUnICJmaXJtYSBkaSBXaW5kb3dzIG5vbiB2YWxpZGEgKCQoJGZpcm1hLlN0YXR1cykpIjsgcmV0dXJuIH0KU2NyaXZpICJpbnN0YWxsbyAkbm9tZSAoZmlybWF0byBkYSAkKCRmaXJtYS5TaWduZXJDZXJ0aWZpY2F0ZS5TdWJqZWN0KSkiCiRjb2RpY2UgPSAiIgp0cnkgewogIGlmICgkbXNpKSB7ICRwciA9IFN0YXJ0LVByb2Nlc3MgLUZpbGVQYXRoIG1zaWV4ZWMuZXhlIC1Bcmd1bWVudExpc3QgIi9pIGAiJGZgIiAvcW4gL25vcmVzdGFydCIgLVdhaXQgLVBhc3NUaHJ1OyAkY29kaWNlID0gJHByLkV4aXRDb2RlIH0KICBlbHNlIHsgICAjIG5pZW50ZSAtV2FpdDogYXNwZXR0ZXJlYmJlIGFuY2hlIGlsIFJ1c3REZXNrICItLXRyYXkiIGNoZSBsJ2FnZ2lvcm5hbWVudG8gcmlhcHJlIChyZXN0ZXJlYmJlIGZlcm1vIHBlciBzZW1wcmUpCiAgICAjIGlsIGZpbGUgc2NhcmljYXRvIGFwcmUgdW4gc2Vjb25kbyBydXN0ZGVzay5leGUgY29uICItLXVwZGF0ZSIgZWQgZXNjZSBzdWJpdG86IHNpIGFzcGV0dGEgY2hlIG5vbiBuZSByZXN0aSBuZXNzdW5vCiAgICAkcHIgPSBTdGFydC1Qcm9jZXNzIC1GaWxlUGF0aCAkZiAtQXJndW1lbnRMaXN0ICItLXVwZGF0ZSIgLVBhc3NUaHJ1CiAgICBpZiAoJHByLldhaXRGb3JFeGl0KDYwMDAwMCkpIHsgJGNvZGljZSA9ICRwci5FeGl0Q29kZSB9IGVsc2UgeyAkY29kaWNlID0gJ25vbiBmaW5pdG8gaW4gMTAgbWludXRpJyB9CiAgICBmb3IgKCRpID0gMDsgJGkgLWx0IDE1MDsgJGkrKykgewogICAgICBpZiAoLW5vdCBAKEdldC1DaW1JbnN0YW5jZSBXaW4zMl9Qcm9jZXNzIC1GaWx0ZXIgIk5hbWUgTElLRSAncnVzdGRlc2slJyIgLUVycm9yQWN0aW9uIFNpbGVudGx5Q29udGludWUgfCBXaGVyZS1PYmplY3QgeyAiJCgkXy5Db21tYW5kTGluZSkiIC1tYXRjaCAnXHMtLXVwZGF0ZVxiJyB9KS5Db3VudCkgeyBicmVhayB9CiAgICAgIFN0YXJ0LVNsZWVwIC1TZWNvbmRzIDIKICAgIH0KICB9Cn0gY2F0Y2ggeyAkY29kaWNlID0gJF8uRXhjZXB0aW9uLk1lc3NhZ2UgfQpmb3IgKCRpID0gMDsgJGkgLWx0IDkwIC1hbmQgKFZlcnNpb25lUkQpIC1uZSAkdjsgJGkrKykgeyBTdGFydC1TbGVlcCAtU2Vjb25kcyAyIH0KU3RhcnQtU2xlZXAgLVNlY29uZHMgNQp0cnkgeyBTdGFydC1TZXJ2aWNlIC1OYW1lIFJ1c3REZXNrIC1FcnJvckFjdGlvbiBTaWxlbnRseUNvbnRpbnVlIH0gY2F0Y2gge30KUmVtb3ZlLUl0ZW0gLUxpdGVyYWxQYXRoICRmIC1Gb3JjZSAtRXJyb3JBY3Rpb24gU2lsZW50bHlDb250aW51ZQokaWQyID0gIiIKZm9yICgkaSA9IDA7ICRpIC1sdCAxMCAtYW5kIC1ub3QgJGlkMjsgJGkrKykgeyAkaWQyID0gKExhbmNpYSAkZXhlICctLWdldC1pZCcpIC1yZXBsYWNlICdbXjAtOV0nLCAnJzsgaWYgKC1ub3QgJGlkMikgeyBTdGFydC1TbGVlcCAtU2Vjb25kcyAzIH0gfQppZiAoKFZlcnNpb25lUkQpIC1lcSAkdikgewogIGlmICgkaWQyIC1hbmQgJGlkIC1hbmQgJGlkMiAtbmUgJGlkKSB7IEVzaXRvICdlcnJvcmUnICJhZ2dpb3JuYXRvIG1hIGwnSUQgZScgY2FtYmlhdG8gKCRpZCAtPiAkaWQyKSIgfSBlbHNlIHsgRXNpdG8gJ29rJyAiZGEgJHZlclJEIiB9Cn0gZWxzZSB7IEVzaXRvICdlcnJvcmUnICJpbnN0YWxsYXppb25lIG5vbiByaXVzY2l0YSAoY29kaWNlICRjb2RpY2UpIiB9Cn0gY2F0Y2ggeyBFc2l0byAnZXJyb3JlJyAiZXJyb3JlIGltcHJldmlzdG86ICQoJF8uRXhjZXB0aW9uLk1lc3NhZ2UpIiB9Cg==')), (New-Object Text.UTF8Encoding $true))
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
  if ($fmMotivo) { Write-Host ""; Write-Host "ATTENZIONE: installato RustDesk ufficiale al posto di FastmediaAssistenza: l'antivirus l'ha tolto (aggiungere la regola Kaspersky, docs/kaspersky.md, e rilanciare il comando)." -ForegroundColor Yellow }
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
} finally {
  # lavoro 89: comunque finisca, se RustDesk e' stato spento qui (lavoro 90: o era fermo apposta) e FastmediaAssistenza non gira,
  # RustDesk si riaccende
  if ($rdSpento) { try {
    $fmS = Get-Service -Name FastmediaAssistenza -ErrorAction SilentlyContinue
    if (-not ((Test-Path -LiteralPath $fmExe) -and $fmS -and "$($fmS.Status)" -eq 'Running')) { Fm-Riaccendi }
  } catch {} }
  Fm-Fine
}
