# Fastmedia Assistenza Remota - installa il programma e attiva l'accesso diretto dei tecnici.
# Sede: Sede Prova 92. Lanciare in PowerShell come Amministratore.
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
function Fm-Esito($m) { try { $j = @{ code = 'CODICEprova92abcdefgh'; hostname = $env:COMPUTERNAME; motivo = "$m"; da = 'comando' } | ConvertTo-Json -Compress; Invoke-RestMethod -UseBasicParsing -Method Post -Uri 'http://localhost:8800/api/pc/esito' -ContentType 'application/json; charset=utf-8' -Body ([Text.Encoding]::UTF8.GetBytes($j)) -TimeoutSec 15 | Out-Null } catch {} }
function Fm-Errore($m) { Write-Host "$m" -ForegroundColor Red; Fm-Esito $m }
if ([Environment]::OSVersion.Version -lt [version]'10.0') { Fm-Errore "Windows troppo vecchio per il programma di assistenza: serve Windows 10 o 11. Non installo niente."; return }
$cfg = '=0nI9s0SLt0SLt0SLt0SLt0SLt0SLt0SLt0SLt0SLt0SLt0SLt0SLt0SLt0SLtkI6ISeltmIsICZpxWY25WauEmdvJHcuITOlRWZz9yL6MHc0RHaiojIpBXYiwiIklGbhZnbp5SY29mcw5iM5UGZlNnI6ISehxWZyJCLiQWasFmdulmLhZ3byBnLykTZkV2ciojI0N3boJye'
# Decisione 55: un PC gia' collegato a un ALTRO server RustDesk (es. il server dedicato di un cliente) non si sposta.
# Si guarda la chiave del server nella configurazione di RustDesk (solo se RustDesk e' installato; lavoro 59: anche FastmediaAssistenza). Va bene: la chiave di
# questa sede; per un server dedicato anche quella della sede Fastmedia (passaggio al server del cliente, lavoro 45);
# lo stesso indirizzo di questa sede (sede reinstallata con chiavi nuove).
$chiaviOk = @('KKKKKKKKKKKKKKKKKKKKKKKKKKKKKKKKKKKKKKKKKKK=')
# chiavi dei server nostri eliminati dalla console (Decisione 58): il PC si sposta, ma non conta come «gia' nostro»
# (la domanda alla console della Decisione 56 si fa lo stesso)
$chiaviTolte = @()
$hostSede = 'sede92.prova.invalid'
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
$controllaConsole = ($false -and ('CODICEprova92abcdefgh' -ne ''))
if ($altro) {
  $motivo = "Questo PC e' gia' collegato a un altro server RustDesk ($altro): non lo sposto. Usa il comando dell'accesso diretto (o l'MSI) di quel server, dalla sua pagina in console. Se era un nostro server eliminato: in console, Server dedicati, premi 'Era un nostro server' e rilancia."
  # Simone 10/12/2026: lo si segnala alla console (admin: «Era un nostro server: sposta i suoi PC»)
  if ('CODICEprova92abcdefgh' -ne '') {
    try {
      $corpo = @{ code = 'CODICEprova92abcdefgh'; hostname = $env:COMPUTERNAME; key = $altroKey; host = $altroHost } | ConvertTo-Json -Compress
      Invoke-RestMethod -UseBasicParsing -Uri 'http://localhost:8800/api/pc/server-sconosciuto' -Method Post -ContentType 'application/json' -Body $corpo -TimeoutSec 15 | Out-Null
    } catch {}
  }
} elseif ($fmDubbio) {
  # lavoro 72 (Decisione 55): nel dubbio il PC non si sposta. Niente segnalazione alla console: la chiave letta non e' sicura
  $motivo = "In un profilo utente di questo PC c'e' una configurazione di RustDesk che potrebbe indicare un altro server, ma non riesco a capire se e' davvero di quell'utente: nel dubbio non sposto il PC. Avvisa Fastmedia: si controlla a mano."
} elseif ($controllaConsole -and -not $giaNostro) {
  # Decisione 56: prima di installare, la console dice se il PC (per nome) e' di un cliente con un server dedicato
  # 11/12/2026: tre tentativi (all'avvio del PC, con GPO o Intune, la rete puo' non essere ancora pronta)
  $corpo = @{ code = 'CODICEprova92abcdefgh'; hostname = $env:COMPUTERNAME } | ConvertTo-Json -Compress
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
  # RustDesk 1.5.5 si avvia con Windows col collegamento "RustDesk Tray" in Esecuzione automatica (provato su Windows, lavoro 90)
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
  # lavoro 90 (Decisione 99): come prima, piu' la riga in "Installazioni non riuscite"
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

$body = @{ code = 'CODICEprova92abcdefgh'; id = $id; password = $accessPw; hostname = $env:COMPUTERNAME; old_id = $prima; segreto = $seg; info = $info; programma = $app } | ConvertTo-Json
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
    [IO.File]::WriteAllText($gFile, [Text.Encoding]::UTF8.GetString([Convert]::FromBase64String('IyBGYXN0bWVkaWEgQXNzaXN0ZW56YSBSZW1vdGEgLSBjb250cm9sbG8gZ2lvcm5hbGllcm8gZGVsIFBDIChsYXZvcm8gMDkpLiBHaXJhIGNvbWUgU1lTVEVNIChVdGlsaXRhJyBkaSBwaWFuaWZpY2F6aW9uZSkuCiMgTWFuZGEgYWxsYSBjb25zb2xlIGkgZGF0aSBkZWwgUEMuIFNlIHVuIGFtbWluaXN0cmF0b3JlIGhhIGRlY2lzbyB1bmEgdmVyc2lvbmUgbnVvdmEgZGkgUnVzdERlc2ssIGxhIGluc3RhbGxhOgojIHNvbG8gZGFsIHNpdG8gdWZmaWNpYWxlIGRpIFJ1c3REZXNrIChpbmRpcml6em8gc2NyaXR0byBxdWkpLCBzb2xvIGNvbiBsJ2ltcHJvbnRhIGdpdXN0YSBlIGxhIGZpcm1hIGRpIFdpbmRvd3MgdmFsaWRhLAojIG1haSB1bmEgdmVyc2lvbmUgcGl1JyB2ZWNjaGlhLCBtYWkgZHVyYW50ZSB1biBjb2xsZWdhbWVudG8uIERhbGxhIGNvbnNvbGUgYXJyaXZhbm8gc29sbyBpbCBudW1lcm8gZSBsZSBpbXByb250ZS4KIyBMYXZvcm8gODM6IHN1aSBQQyBjb24gRmFzdG1lZGlhQXNzaXN0ZW56YSBhZ2dpb3JuYSBxdWVsbG8sIGNvbiBsZSBzdGVzc2UgcmVnb2xlOiBzb2xvIGRhbGxlIHJlbGVhc2UgZGkKIyBmYXN0bWVkaWEtY2xpZW50IChpbmRpcml6em8gc2NyaXR0byBxdWkpLCBzb2xvIGNvbiBsJ2ltcHJvbnRhIGdpdXN0YSAoaWwgcHJvZ3JhbW1hIG5vbiBlJyBmaXJtYXRvKSwgc3Rlc3NvIElEIGUgc2VydmVyLgojIExhdm9ybyA5MCAoRGVjaXNpb25lIDk5KTogUnVzdERlc2sgbGFzY2lhdG8gZmVybW8gZGEgY29tYW5kbyBvIE1TSSBwYXNzYW5kbyBhIEZhc3RtZWRpYUFzc2lzdGVuemEgc2kgdG9nbGllIGRhbCBnaW9ybm8gZG9wbyBzZQojIEZhc3RtZWRpYUFzc2lzdGVuemEgZnVuemlvbmE7IHNlIEZhc3RtZWRpYUFzc2lzdGVuemEgbm9uIGMnZScgcGl1JyBvIG5vbiBwYXJ0ZSAoYW5jaGUgZG9wbyB1biBhZ2dpb3JuYW1lbnRvKSBzaSByaW1ldHRlIFJ1c3REZXNrCiMgdWZmaWNpYWxlIChyaWFjY2VzbywgbyBpbnN0YWxsYXRvIHNvbG8gZGFsIHNpdG8gZGkgUnVzdERlc2sgY29uIGltcHJvbnRhIGUgZmlybWEpLCBjb24gbGEgcGFzc3dvcmQgbWFuZGF0YSBhbGxhIGNvbnNvbGUuCiMgTGF2b3JvIDkxOiBkb3BvIHF1ZWwgcmlwaWVnbyBSdXN0RGVzayByZXN0YSBpbCBwcm9ncmFtbWEgZGVsIFBDIChGYXN0bWVkaWFBc3Npc3RlbnphIGZlcm1vLCBtYWkgYWdnaW9ybmF0bykgZmlubyBhIHVuIGNvbWFuZG8gbyBNU0kgbnVvdm8uCiMgTGF2b3JvIDkyOiBSdXN0RGVzayBlIEZhc3RtZWRpYUFzc2lzdGVuemEgYWNjZXNpIGluc2llbWUgY29uIGxvIHN0ZXNzbyBJRCAoc2VuemEgc2Vnbm8gZGVsIHJpcGllZ28pOiBSdXN0RGVzayBmZXJtbyBjb21lIGRvcG8gdW4gcGFzc2FnZ2lvLgokRXJyb3JBY3Rpb25QcmVmZXJlbmNlID0gIlN0b3AiCiRQcm9ncmVzc1ByZWZlcmVuY2UgPSAiU2lsZW50bHlDb250aW51ZSIKW05ldC5TZXJ2aWNlUG9pbnRNYW5hZ2VyXTo6U2VjdXJpdHlQcm90b2NvbCA9IFtOZXQuU2VjdXJpdHlQcm90b2NvbFR5cGVdOjpUbHMxMgojIGxhdm9ybyA4NCAoRGVjaXNpb25lIDk2KTogdmVyc2lvbmUgZGkgcXVlc3RvIHNjcmlwdC4gTG8gc2NyaXB0IGUnIGxvIHN0ZXNzbyBzdSB0dXR0aSBpIFBDOyBjb25zb2xlIGUgbnVtZXJvIGRlbCBzZXJ2ZXIKIyBzdGFubm8gaW4gZ2lyby5qc29uIGFjY2FudG8gKGNhcnRlbGxhIGRpIFNZU1RFTSkuIFNpIGFnZ2lvcm5hIGRhIHNvbG8sIHNvbG8gZGFsbGUgcmVsZWFzZSBkZWwgbm9zdHJvIEdpdEh1YiAoc290dG8pLgokZ2lyb1ZlciA9IDQKJG1hc3RlciA9ICdodHRwOi8vbG9jYWxob3N0Ojg4MDAnOyAkc2VkZSA9ICcxJwokZGlyID0gIiRlbnY6d2luZGlyXFN5c3RlbTMyXGNvbmZpZ1xzeXN0ZW1wcm9maWxlXEFwcERhdGFcTG9jYWxcRmFzdG1lZGlhIgokbG9nID0gSm9pbi1QYXRoICRkaXIgImdpcm8ubG9nIgpmdW5jdGlvbiBTY3JpdmkoJHQpIHsgdHJ5IHsgQWRkLUNvbnRlbnQgLUxpdGVyYWxQYXRoICRsb2cgLVZhbHVlICgiezB9IHsxfSIgLWYgKEdldC1EYXRlIC1Gb3JtYXQgJ3l5eXktTU0tZGQgSEg6bW06c3MnKSwgJHQpIH0gY2F0Y2gge30gfQp0cnkgeyBpZiAoKEdldC1JdGVtIC1MaXRlcmFsUGF0aCAkbG9nIC1FcnJvckFjdGlvbiBTdG9wKS5MZW5ndGggLWd0IDIwMEtCKSB7IFJlbW92ZS1JdGVtIC1MaXRlcmFsUGF0aCAkbG9nIC1Gb3JjZSB9IH0gY2F0Y2gge30KZnVuY3Rpb24gQ29sbGVnYXRvKCRwKSB7IHRyeSB7ICRpID0gR2V0LUl0ZW0gLUxpdGVyYWxQYXRoICRwIC1Gb3JjZSAtRXJyb3JBY3Rpb24gU3RvcDsgcmV0dXJuIFtib29sXSgkaS5BdHRyaWJ1dGVzIC1iYW5kIFtJTy5GaWxlQXR0cmlidXRlc106OlJlcGFyc2VQb2ludCkgfSBjYXRjaCB7IHJldHVybiAkZmFsc2UgfSB9CiRnakZpbGUgPSBKb2luLVBhdGggJGRpciAiZ2lyby5qc29uIgppZiAoJG1hc3Rlci5TdGFydHNXaXRoKCdfXycpIC1vciAkc2VkZS5TdGFydHNXaXRoKCdfXycpKSB7CiAgIyBzY3JpcHQgdWd1YWxlIHBlciB0dXR0aTogaSBkYXRpIGRlbCBQQyBkYSBnaXJvLmpzb24gKG1haSBkYSB1biBjb2xsZWdhbWVudG8pCiAgdHJ5IHsKICAgIGlmIChDb2xsZWdhdG8gJGdqRmlsZSkgeyB0aHJvdyAiZ2lyby5qc29uIGUnIHVuIGNvbGxlZ2FtZW50byIgfQogICAgJGdqID0gR2V0LUNvbnRlbnQgLUxpdGVyYWxQYXRoICRnakZpbGUgLVJhdyAtRXJyb3JBY3Rpb24gU3RvcCB8IENvbnZlcnRGcm9tLUpzb24KICAgIGlmICgiJCgkZ2oubWFzdGVyKSIgLWNtYXRjaCAnXmh0dHBzPzovL1tBLVphLXowLTkuLV0rKDpbMC05XXsxLDV9KT8kJykgeyAkbWFzdGVyID0gIiQoJGdqLm1hc3RlcikiIH0gICAjIGh0dHA6IGRlbW8gZSBwcm92ZQogICAgaWYgKCIkKCRnai5zZWRlKSIgLWNtYXRjaCAnXlswLTldezEsOX0kJykgeyAkc2VkZSA9ICIkKCRnai5zZWRlKSIgfQogIH0gY2F0Y2gge30KICBpZiAoJG1hc3Rlci5TdGFydHNXaXRoKCdfXycpIC1vciAkc2VkZS5TdGFydHNXaXRoKCdfXycpKSB7IFNjcml2aSAibWFuY2EgZ2lyby5qc29uOiBuaWVudGUgZGEgZmFyZSAocmlsYW5jaWFyZSBpbCBjb21hbmRvIGRlbGwnYWNjZXNzbyBkaXJldHRvKSI7IHJldHVybiB9Cn0gZWxzZSB7CiAgIyBzY3JpcHQgY29sIG5vbWUgZGVsbGEgY29uc29sZSBkZW50cm8gKGNvbWFuZG8gbyBNU0kpOiBzY3JpdmUgZ2lyby5qc29uIHBlciBxdWFuZG8gc2kgYWdnaW9ybmVyYScgYSBxdWVsbG8gdWd1YWxlIHBlciB0dXR0aS4KICAjIFNlbXByZSwgbm9uIHNvbG8gc2UgbWFuY2E6IHVuIFBDIHBhc3NhdG8gYSB1biBhbHRybyBzZXJ2ZXIgY29sIGNvbWFuZG8gZGV2ZSBhdmVyZSBpIGRhdGkgZGVsIHNlcnZlciBkaSBhZGVzc28KICB0cnkgeyBpZiAoLW5vdCAoQ29sbGVnYXRvICRkaXIpIC1hbmQgLW5vdCAoQ29sbGVnYXRvICRnakZpbGUpKSB7IFtJTy5GaWxlXTo6V3JpdGVBbGxUZXh0KCRnakZpbGUsIChAeyBtYXN0ZXIgPSAkbWFzdGVyOyBzZWRlID0gJHNlZGUgfSB8IENvbnZlcnRUby1Kc29uIC1Db21wcmVzcykpIH0gfSBjYXRjaCB7fQp9CiRzZWdGaWxlID0gSm9pbi1QYXRoICRkaXIgInBjLXNlZ3JldG8udHh0IgokZXhlID0gSm9pbi1QYXRoICRlbnY6UHJvZ3JhbUZpbGVzICJSdXN0RGVza1xydXN0ZGVzay5leGUiCiRyZEV4ZSA9ICRleGUKIyBsYXZvcm8gNTk6IGNvbCBwcm9ncmFtbWEgY29sIG1hcmNoaW8gc2kgbGVnZ29ubyBpIGRhdGkgZGEgRmFzdG1lZGlhQXNzaXN0ZW56YSAobGF2b3JvIDgzOiBlIHNpIGFnZ2lvcm5hIHF1ZWxsbykKJGZtID0gSm9pbi1QYXRoICRlbnY6UHJvZ3JhbUZpbGVzICJGYXN0bWVkaWFBc3Npc3RlbnphXEZhc3RtZWRpYUFzc2lzdGVuemEuZXhlIgojIGxhdm9ybyA5MDogaWwgcHJvZ3JhbW1hIHNpIGxhbmNpYSBzb2xvIHNlIGMnZScgKGwnYW50aXZpcnVzIHB1bycgdG9nbGllcmxvIGluIHF1YWxzaWFzaSBtb21lbnRvKTsgdW4gc3VvIGVycm9yZSBub24gZmVybWEgbG8gc2NyaXB0CmZ1bmN0aW9uIExhbmNpYSgkZiwgW3N0cmluZ1tdXSRhKSB7IGlmICgtbm90IChUZXN0LVBhdGggLUxpdGVyYWxQYXRoICRmKSkgeyByZXR1cm4gIiIgfTsgdHJ5IHsgcmV0dXJuICgoJiAkZiBAYSB8IE91dC1TdHJpbmcpLlRyaW0oKSkgfSBjYXRjaCB7IHJldHVybiAiIiB9IH0KZnVuY3Rpb24gU2Vydml6aW8oJG4pIHsgR2V0LVNlcnZpY2UgLU5hbWUgJG4gLUVycm9yQWN0aW9uIFNpbGVudGx5Q29udGludWUgfQpmdW5jdGlvbiBHaXJhKCRuKSB7CiAgIyBpbCBzZXJ2aXppbyBjJ2UnLCBub24gZScgZGlzYXR0aXZhdG8gZSBnaXJhIChzZSBlJyBmZXJtbyBzaSBwcm92YSBhZCBhdnZpYXJsbywgYWwgbWFzc2ltbyAyMCBzZWNvbmRpKQogICRzID0gU2Vydml6aW8gJG4KICBpZiAoLW5vdCAkcyAtb3IgIiQoJHMuU3RhcnRUeXBlKSIgLWVxICdEaXNhYmxlZCcpIHsgcmV0dXJuICRmYWxzZSB9CiAgaWYgKCIkKCRzLlN0YXR1cykiIC1uZSAnUnVubmluZycpIHsgU3RhcnQtU2VydmljZSAtTmFtZSAkbiAtRXJyb3JBY3Rpb24gU2lsZW50bHlDb250aW51ZTsgZm9yICgkaSA9IDA7ICRpIC1sdCAxMCAtYW5kICIkKChTZXJ2aXppbyAkbikuU3RhdHVzKSIgLW5lICdSdW5uaW5nJzsgJGkrKykgeyBTdGFydC1TbGVlcCAtU2Vjb25kcyAyIH0gfQogIHJldHVybiAiJCgoU2Vydml6aW8gJG4pLlN0YXR1cykiIC1lcSAnUnVubmluZycKfQokc2Vnbm9GZXJtbyA9IEpvaW4tUGF0aCAkZW52OlByb2dyYW1EYXRhICJGYXN0bWVkaWFccnVzdGRlc2stZmVybW8udHh0IgokcmRWYXNzb2lvID0gSm9pbi1QYXRoICRlbnY6UHJvZ3JhbURhdGEgIk1pY3Jvc29mdFxXaW5kb3dzXFN0YXJ0IE1lbnVcUHJvZ3JhbXNcU3RhcnR1cFxSdXN0RGVzayBUcmF5LmxuayIKZnVuY3Rpb24gQ29sbGVnYW1lbnRvKCRwKSB7IHRyeSB7ICRpID0gR2V0LUl0ZW0gLUxpdGVyYWxQYXRoICRwIC1Gb3JjZSAtRXJyb3JBY3Rpb24gU3RvcDsgcmV0dXJuIFtib29sXSgkaS5BdHRyaWJ1dGVzIC1iYW5kIFtJTy5GaWxlQXR0cmlidXRlc106OlJlcGFyc2VQb2ludCkgfSBjYXRjaCB7IHJldHVybiAkZmFsc2UgfSB9CiMgY2FydGVsbGEgZGkgU1lTVEVNIG8gZGVnbGkgYW1taW5pc3RyYXRvcmkgKGNvbWUgRm0tRmlkYXRvIGRlbCBjb21hbmRvKSwgbm9uIHVuIGNvbGxlZ2FtZW50bwpmdW5jdGlvbiBGaWRhdGEoJHApIHsgaWYgKC1ub3QgKFRlc3QtUGF0aCAtTGl0ZXJhbFBhdGggJHApIC1vciAoQ29sbGVnYW1lbnRvICRwKSkgeyByZXR1cm4gJGZhbHNlIH07IHRyeSB7ICRvID0gKEdldC1BY2wgLUxpdGVyYWxQYXRoICRwIC1FcnJvckFjdGlvbiBTdG9wKS5HZXRPd25lcihbU2VjdXJpdHkuUHJpbmNpcGFsLlNlY3VyaXR5SWRlbnRpZmllcl0pLlZhbHVlIH0gY2F0Y2ggeyByZXR1cm4gJGZhbHNlIH07IHJldHVybiAoQCgnUy0xLTUtMTgnLCAnUy0xLTUtMzItNTQ0JykgLWNvbnRhaW5zICRvKSB9CiMgbGF2b3JvIDkxOiBkb3BvIHVuIHJpcGllZ28gZGVsIGdpcm8gUnVzdERlc2sgZScgaWwgcHJvZ3JhbW1hIGRlbCBQQyBmaW5jaGUnIGdpcmEuIEZhc3RtZWRpYUFzc2lzdGVuemEgcmVzdGEgZmVybW8gZSBkaXNhdHRpdmF0bzogbmllbnRlCiMgYWdnaW9ybmFtZW50bywgbmllbnRlIHJpYWNjZW5zaW9uZSwgbmllbnRlIFJ1c3REZXNrIHRvbHRvLCBhbGxhIGNvbnNvbGUgIlJ1c3REZXNrIi4gU2Vnbm86IGlsIGZpbGUgc2NyaXR0byBkYSBSaWFjY2VuZGkgb3BwdXJlIChQQyBwYXNzYXRpCiMgYSBSdXN0RGVzayBkYSBnaXJvLXYyLCBzZW56YSBpbCBmaWxlKSBpbCBzZXJ2aXppbyBkaSBGYXN0bWVkaWFBc3Npc3RlbnphIGRpc2F0dGl2YXRvLiBTaSB0b3JuYSBhIEZhc3RtZWRpYUFzc2lzdGVuemEgc29sbyByaWxhbmNpYW5kbyBpbAojIGNvbWFuZG8gbyBsJ01TSSwgY2hlIGZlcm1hbm8gZSBkaXNhdHRpdmFubyBSdXN0RGVzazogZGEgbGknIGlsIHNlZ25vIG5vbiB2YWxlIHBpdScgZSBzaSB0b2dsaWUKJHNlZ25vUmlwaWVnbyA9IEpvaW4tUGF0aCAkZW52OlByb2dyYW1EYXRhICJGYXN0bWVkaWFccmlwaWVnby1ydXN0ZGVzay50eHQiCiRyZEluVXNvID0gKFRlc3QtUGF0aCAtTGl0ZXJhbFBhdGggJHJkRXhlKSAtYW5kIFtib29sXShTZXJ2aXppbyAnUnVzdERlc2snKSAtYW5kICIkKChTZXJ2aXppbyAnUnVzdERlc2snKS5TdGFydFR5cGUpIiAtbmUgJ0Rpc2FibGVkJwokc3VSdXN0RGVzayA9ICRmYWxzZQppZiAoLW5vdCAkcmRJblVzbykgewogIGlmICgoVGVzdC1QYXRoIC1MaXRlcmFsUGF0aCAkc2Vnbm9SaXBpZWdvKSAtYW5kIC1ub3QgKENvbGxlZ2FtZW50byAkc2Vnbm9SaXBpZWdvKSkgeyBSZW1vdmUtSXRlbSAtTGl0ZXJhbFBhdGggJHNlZ25vUmlwaWVnbyAtRm9yY2UgLUVycm9yQWN0aW9uIFNpbGVudGx5Q29udGludWUgfQp9IGVsc2VpZiAoKFRlc3QtUGF0aCAtTGl0ZXJhbFBhdGggJGZtKSAtYW5kICgoKFRlc3QtUGF0aCAtTGl0ZXJhbFBhdGggJHNlZ25vUmlwaWVnbykgLWFuZCAtbm90IChDb2xsZWdhbWVudG8gJHNlZ25vUmlwaWVnbykgLWFuZCAoRmlkYXRhIChTcGxpdC1QYXRoIC1QYXJlbnQgJHNlZ25vUmlwaWVnbykpKSAtb3IgIiQoKFNlcnZpemlvICdGYXN0bWVkaWFBc3Npc3RlbnphJykuU3RhcnRUeXBlKSIgLWVxICdEaXNhYmxlZCcpIC1hbmQgKEdpcmEgJ1J1c3REZXNrJykpIHsKICAkc3VSdXN0RGVzayA9ICR0cnVlCiAgIyBtYWkgZHVlIHByb2dyYW1taSBhY2Nlc2kgY29uIGxvIHN0ZXNzbyBJRDogRmFzdG1lZGlhQXNzaXN0ZW56YSByZXN0YSBmZXJtbyBlIGRpc2F0dGl2YXRvCiAgaWYgKFNlcnZpemlvICdGYXN0bWVkaWFBc3Npc3RlbnphJykgewogICAgaWYgKCIkKChTZXJ2aXppbyAnRmFzdG1lZGlhQXNzaXN0ZW56YScpLlN0YXR1cykiIC1uZSAnU3RvcHBlZCcpIHsgU3RvcC1TZXJ2aWNlIC1OYW1lIEZhc3RtZWRpYUFzc2lzdGVuemEgLUZvcmNlIC1FcnJvckFjdGlvbiBTaWxlbnRseUNvbnRpbnVlIH0KICAgIGlmICgiJCgoU2Vydml6aW8gJ0Zhc3RtZWRpYUFzc2lzdGVuemEnKS5TdGFydFR5cGUpIiAtbmUgJ0Rpc2FibGVkJykgeyB0cnkgeyBTZXQtU2VydmljZSAtTmFtZSBGYXN0bWVkaWFBc3Npc3RlbnphIC1TdGFydHVwVHlwZSBEaXNhYmxlZCAtRXJyb3JBY3Rpb24gU3RvcCB9IGNhdGNoIHt9IH0KICB9CiAgU2NyaXZpICJSdXN0RGVzayBlJyBpbCBwcm9ncmFtbWEgZGVsIFBDIGRvcG8gdW4gcmlwaWVnbzogRmFzdG1lZGlhQXNzaXN0ZW56YSByZXN0YSBmZXJtbyAoc2kgdG9ybmEgcmlsYW5jaWFuZG8gaWwgY29tYW5kbyBvIGwnTVNJKSIKfQokZm1PayA9ICgtbm90ICRzdVJ1c3REZXNrKSAtYW5kIChUZXN0LVBhdGggLUxpdGVyYWxQYXRoICRmbSkgLWFuZCAoR2lyYSAnRmFzdG1lZGlhQXNzaXN0ZW56YScpCiMgbGF2b3JvIDkyIChEZWNpc2lvbmUgMTAxKTogUnVzdERlc2sgZSBGYXN0bWVkaWFBc3Npc3RlbnphIGFjY2VzaSBpbnNpZW1lIGNvbiBsbyBzdGVzc28gSUQsIHNlbnphIHNlZ25vIGRlbCByaXBpZWdvIChsbyBzdGF0byBsYXNjaWF0bwojIGRhIGdpcm8tdjIgcXVhbmRvIGFnZ2lvcm5hdmEgRmFzdG1lZGlhQXNzaXN0ZW56YSBkb3BvIHVuIHJpcGllZ28pLiBGYXN0bWVkaWFBc3Npc3RlbnphIGdpcmE6IFJ1c3REZXNrIHNpIGZlcm1hIGUgc2kgZGlzYXR0aXZhIGNvbWUgZG9wbwojIHVuIHBhc3NhZ2dpbyAocHJvY2Vzc2kgY2hpdXNpLCB2YXNzb2lvIHRvbHRvLCBzZWdubyBjb24gZGF0YSBlIElEOiBsbyB0b2dsaWUgaWwgZ2lybyBkYWwgZ2lvcm5vIGRvcG8pLCBjb2xsZWdhbWVudG8gdmVyc28KIyBGYXN0bWVkaWFBc3Npc3RlbnphLiBJRCBkaXZlcnNvIG8gbm9uIGxldHRvOiBuaWVudGUgKHJlc3RhIGxhIHJlZ29sYSBkaSBzb3R0bywgY29tZSBwcmltYSkKaWYgKCRmbU9rIC1hbmQgJHJkSW5Vc28gLWFuZCAiJCgoU2Vydml6aW8gJ1J1c3REZXNrJykuU3RhdHVzKSIgLWVxICdSdW5uaW5nJykgewogICRpZFJkQSA9IChMYW5jaWEgJHJkRXhlICctLWdldC1pZCcpIC1yZXBsYWNlICdbXjAtOV0nLCAnJwogICRpZEZtQSA9IChMYW5jaWEgJGZtICctLWdldC1pZCcpIC1yZXBsYWNlICdbXjAtOV0nLCAnJwogIGlmICgkaWRSZEEgLWFuZCAkaWRSZEEgLWVxICRpZEZtQSkgewogICAgU3RvcC1TZXJ2aWNlIC1OYW1lIFJ1c3REZXNrIC1Gb3JjZSAtRXJyb3JBY3Rpb24gU2lsZW50bHlDb250aW51ZQogICAgdHJ5IHsgU2V0LVNlcnZpY2UgLU5hbWUgUnVzdERlc2sgLVN0YXJ0dXBUeXBlIERpc2FibGVkIC1FcnJvckFjdGlvbiBTdG9wIH0gY2F0Y2gge30KICAgIEdldC1Qcm9jZXNzIC1OYW1lIHJ1c3RkZXNrIC1FcnJvckFjdGlvbiBTaWxlbnRseUNvbnRpbnVlIHwgU3RvcC1Qcm9jZXNzIC1Gb3JjZSAtRXJyb3JBY3Rpb24gU2lsZW50bHlDb250aW51ZQogICAgdHJ5IHsgaWYgKChUZXN0LVBhdGggLUxpdGVyYWxQYXRoICRyZFZhc3NvaW8gLVBhdGhUeXBlIExlYWYpIC1hbmQgLW5vdCAoQ29sbGVnYW1lbnRvICRyZFZhc3NvaW8pIC1hbmQgKChOZXctT2JqZWN0IC1Db21PYmplY3QgV1NjcmlwdC5TaGVsbCkuQ3JlYXRlU2hvcnRjdXQoJHJkVmFzc29pbykuVGFyZ2V0UGF0aCAtZXEgJHJkRXhlKSkgeyBSZW1vdmUtSXRlbSAtTGl0ZXJhbFBhdGggJHJkVmFzc29pbyAtRm9yY2UgLUVycm9yQWN0aW9uIFNpbGVudGx5Q29udGludWUgfSB9IGNhdGNoIHt9CiAgICB0cnkgewogICAgICBpZiAoKEZpZGF0YSAoU3BsaXQtUGF0aCAtUGFyZW50ICRzZWdub0Zlcm1vKSkgLWFuZCAtbm90ICgoVGVzdC1QYXRoIC1MaXRlcmFsUGF0aCAkc2Vnbm9GZXJtbykgLWFuZCAtbm90IChDb2xsZWdhbWVudG8gJHNlZ25vRmVybW8pIC1hbmQgKChHZXQtQ29udGVudCAtTGl0ZXJhbFBhdGggJHNlZ25vRmVybW8gLVJhdykgLW1hdGNoICdeXGR7NH0tXGRcZC1cZFxkVFxkXGQ6XGRcZDpcZFxkWicpKSkgewogICAgICAgIFtJTy5GaWxlXTo6RGVsZXRlKCRzZWdub0Zlcm1vKTsgW0lPLkZpbGVdOjpXcml0ZUFsbFRleHQoJHNlZ25vRmVybW8sICIkKChHZXQtRGF0ZSkuVG9Vbml2ZXJzYWxUaW1lKCkuVG9TdHJpbmcoJ3l5eXktTU0tZGRUSEg6bW06c3NaJykpICRpZEZtQSIpCiAgICAgIH0KICAgIH0gY2F0Y2ggeyBTY3JpdmkgInNlZ25vIGRlbCBwYXNzYWdnaW8gbm9uIHNjcml0dG86ICQoJF8uRXhjZXB0aW9uLk1lc3NhZ2UpIiB9CiAgICB0cnkgewogICAgICAkc2ggPSBOZXctT2JqZWN0IC1Db21PYmplY3QgV1NjcmlwdC5TaGVsbAogICAgICBmb3JlYWNoICgkZCBpbiBAKChKb2luLVBhdGggJGVudjpQcm9ncmFtRGF0YSAiTWljcm9zb2Z0XFdpbmRvd3NcU3RhcnQgTWVudVxQcm9ncmFtcyIpLCAoSm9pbi1QYXRoICRlbnY6UFVCTElDICJEZXNrdG9wIikpKSB7CiAgICAgICAgJGwgPSBKb2luLVBhdGggJGQgIkFzc2lzdGVuemEgRmFzdG1lZGlhLmxuayIKICAgICAgICBpZiAoKFRlc3QtUGF0aCAtTGl0ZXJhbFBhdGggJGwgLVBhdGhUeXBlIExlYWYpIC1hbmQgLW5vdCAoQ29sbGVnYW1lbnRvICRsKSAtYW5kICRzaC5DcmVhdGVTaG9ydGN1dCgkbCkuVGFyZ2V0UGF0aCAtZXEgJHJkRXhlKSB7CiAgICAgICAgICAkYyA9ICRzaC5DcmVhdGVTaG9ydGN1dCgkbCk7ICRjLlRhcmdldFBhdGggPSAkZm07ICRjLldvcmtpbmdEaXJlY3RvcnkgPSAoU3BsaXQtUGF0aCAtUGFyZW50ICRmbSkKICAgICAgICAgICRpY28gPSBKb2luLVBhdGggJGVudjpQcm9ncmFtRGF0YSAiRmFzdG1lZGlhXGZhc3RtZWRpYS5pY28iOyAkYy5JY29uTG9jYXRpb24gPSAkKGlmIChUZXN0LVBhdGggLUxpdGVyYWxQYXRoICRpY28pIHsgIiRpY28sMCIgfSBlbHNlIHsgIiRmbSwwIiB9KTsgJGMuU2F2ZSgpCiAgICAgICAgfQogICAgICB9CiAgICB9IGNhdGNoIHsgU2NyaXZpICJjb2xsZWdhbWVudG8gbm9uIHNpc3RlbWF0bzogJCgkXy5FeGNlcHRpb24uTWVzc2FnZSkiIH0KICAgIFNjcml2aSAiUnVzdERlc2sgZSBGYXN0bWVkaWFBc3Npc3RlbnphIGFjY2VzaSBpbnNpZW1lIGNvbiBsbyBzdGVzc28gSUQgKCRpZEZtQSk6IFJ1c3REZXNrIGZlcm1hdG8gZSBkaXNhdHRpdmF0bywgcmVzdGEgRmFzdG1lZGlhQXNzaXN0ZW56YSIKICB9Cn0KJHJkRmVybW8gPSAoVGVzdC1QYXRoIC1MaXRlcmFsUGF0aCAkcmRFeGUpIC1hbmQgIiQoKFNlcnZpemlvICdSdXN0RGVzaycpLlN0YXJ0VHlwZSkiIC1lcSAnRGlzYWJsZWQnCiMgRmFzdG1lZGlhQXNzaXN0ZW56YSBlcmEgaWwgcHJvZ3JhbW1hIGRlbCBQQyAoYydlJyBpbCBwcm9ncmFtbWEsIGlsIHN1byBzZXJ2aXppbyBvIGlsIHNlZ25vIGRlbCBwYXNzYWdnaW8pIG1hIG5vbiBmdW56aW9uYSwgZSBSdXN0RGVzawojIG5vbiBnaXJhOiBpbCBQQyBlJyBzZW56YSBwcm9ncmFtbWEgYWNjZXNvLiBTaSByaW1ldHRlIFJ1c3REZXNrIHVmZmljaWFsZSAocGl1JyBzb3R0bywgcHJpbWEgZGkgcGFybGFyZSBjb24gbGEgY29uc29sZSkKJGZtVHJhY2NlID0gKFRlc3QtUGF0aCAtTGl0ZXJhbFBhdGggJGZtKSAtb3IgW2Jvb2xdKFNlcnZpemlvICdGYXN0bWVkaWFBc3Npc3RlbnphJykgLW9yIChUZXN0LVBhdGggLUxpdGVyYWxQYXRoICRzZWdub0Zlcm1vKQokcmlwaWVnbyA9ICIiCmlmICgkZm1UcmFjY2UgLWFuZCAtbm90ICRmbU9rIC1hbmQgLW5vdCAoKFRlc3QtUGF0aCAtTGl0ZXJhbFBhdGggJHJkRXhlKSAtYW5kIChHaXJhICdSdXN0RGVzaycpKSkgewogICRyaXBpZWdvID0gJChpZiAoLW5vdCAoVGVzdC1QYXRoIC1MaXRlcmFsUGF0aCAkZm0pKSB7ICJGYXN0bWVkaWFBc3Npc3RlbnphIG5vbiBjJ2UnIHBpdScgKHRvbHRvIGRhbGwnYW50aXZpcnVzPykiIH0gZWxzZSB7ICJpbCBzZXJ2aXppbyBkaSBGYXN0bWVkaWFBc3Npc3RlbnphIG5vbiBwYXJ0ZSIgfSkKfQokY29uTWFyY2hpbyA9IFRlc3QtUGF0aCAtTGl0ZXJhbFBhdGggJGZtCmlmICgkcmlwaWVnbyAtb3IgJHN1UnVzdERlc2spIHsgJGNvbk1hcmNoaW8gPSAkZmFsc2UgfQplbHNlaWYgKCRjb25NYXJjaGlvIC1hbmQgJGZtT2sgLWFuZCAkcmRGZXJtbykge30gICAjIFJ1c3REZXNrIGZlcm1vIGFwcG9zdGEgKGxhdm9ybyA5MCk6IGlsIHByb2dyYW1tYSBlJyBGYXN0bWVkaWFBc3Npc3RlbnphLCBsJ0lEIGRpIFJ1c3REZXNrIG5vbiBjb250YQplbHNlaWYgKCRjb25NYXJjaGlvIC1hbmQgKFRlc3QtUGF0aCAtTGl0ZXJhbFBhdGggJGV4ZSkpIHsKICAjIGNvbWUgaWwgY29tYW5kbzogc2UgYydlJyBhbmNoZSBSdXN0RGVzayBjb24gdW4gYWx0cm8gSUQsIGlsIHByb2dyYW1tYSByZWdpc3RyYXRvIGluIGNvbnNvbGUgZScgUnVzdERlc2sKICAkaWRSZCA9IChMYW5jaWEgJGV4ZSAnLS1nZXQtaWQnKSAtcmVwbGFjZSAnW14wLTldJywgJycKICAkaWRGbSA9IChMYW5jaWEgJGZtICctLWdldC1pZCcpIC1yZXBsYWNlICdbXjAtOV0nLCAnJwogIGlmICgkaWRSZCAtYW5kICRpZEZtIC1uZSAkaWRSZCkgeyAkY29uTWFyY2hpbyA9ICRmYWxzZSB9Cn0KaWYgKCRjb25NYXJjaGlvKSB7ICRleGUgPSAkZm0gfQojIGxhdm9ybyA4MzogcmVsZWFzZSBkaSBGYXN0bWVkaWFBc3Npc3RlbnphIGluc3RhbGxhdGEsIGRhbCBzZWdubyBjaGUgbGFzY2lhbm8gY29tYW5kbyBlIE1TSSAodW4gY29sbGVnYW1lbnRvIG5vbiBzaSBsZWdnZSkKJHNlZ25vUmVsID0gSm9pbi1QYXRoICRlbnY6UHJvZ3JhbURhdGEgIkZhc3RtZWRpYVxwcm9ncmFtbWEtcmVsZWFzZS50eHQiCmZ1bmN0aW9uIExlZ2dpUmVsZWFzZSB7CiAgdHJ5IHsKICAgIGlmICgoQ29sbGVnYW1lbnRvICRzZWdub1JlbCkgLW9yIC1ub3QgKEZpZGF0YSAoU3BsaXQtUGF0aCAtUGFyZW50ICRzZWdub1JlbCkpIC1vciAtbm90IChUZXN0LVBhdGggLUxpdGVyYWxQYXRoICRzZWdub1JlbCkpIHsgcmV0dXJuICIiIH0KICAgICRyID0gKEdldC1Db250ZW50IC1MaXRlcmFsUGF0aCAkc2Vnbm9SZWwgLVJhdyAtRXJyb3JBY3Rpb24gU3RvcCkuVHJpbSgpCiAgICBpZiAoJHIgLWNtYXRjaCAnXnZbMC05XXsxLDN9XC5bMC05XXsxLDN9XC5bMC05XXsxLDN9LWZtWzAtOV17MSw0fVx6JykgeyByZXR1cm4gJHIgfQogIH0gY2F0Y2gge30KICByZXR1cm4gIiIKfQpmdW5jdGlvbiBWZXJzaW9uZVJlbCgkcikgeyBpZiAoIiRyIiAtY21hdGNoICdedihbMC05XXsxLDN9KVwuKFswLTldezEsM30pXC4oWzAtOV17MSwzfSktZm0oWzAtOV17MSw0fSlceicpIHsgcmV0dXJuIFt2ZXJzaW9uXSgiezB9LnsxfS57Mn0uezN9IiAtZiAkbWF0Y2hlc1sxXSwgJG1hdGNoZXNbMl0sICRtYXRjaGVzWzNdLCAkbWF0Y2hlc1s0XSkgfTsgcmV0dXJuICRudWxsIH0KJHJlbEZtID0gJChpZiAoJGNvbk1hcmNoaW8pIHsgTGVnZ2lSZWxlYXNlIH0gZWxzZSB7ICIiIH0pCmlmICgtbm90IChUZXN0LVBhdGggLUxpdGVyYWxQYXRoICRzZWdGaWxlKSAtb3IgKC1ub3QgKFRlc3QtUGF0aCAtTGl0ZXJhbFBhdGggJGV4ZSkgLWFuZCAtbm90ICRyaXBpZWdvKSkgeyBTY3JpdmkgIm1hbmNhIFJ1c3REZXNrIG8gaWwgc2VncmV0byBkZWwgUEM6IG5pZW50ZSBkYSBmYXJlIjsgcmV0dXJuIH0KJHNlZyA9ICgoR2V0LUNvbnRlbnQgLUxpdGVyYWxQYXRoICRzZWdGaWxlIC1SYXcpIC1yZXBsYWNlICdbXkEtWmEtejAtOV8tXScsICcnKQokaWQgPSAiIgojIGxhdm9ybyA5MDogY29sIHJpcGllZ28gbCdJRCByZWdpc3RyYXRvIGluIGNvbnNvbGUgZScgcXVlbGxvIGRpIEZhc3RtZWRpYUFzc2lzdGVuemEgKHNlIHJpc3BvbmRlIGFuY29yYSkgbyBxdWVsbG8gc2FsdmF0byBkYWwgY29tYW5kbwokaWQgPSAoTGFuY2lhICQoaWYgKCRyaXBpZWdvKSB7ICRmbSB9IGVsc2UgeyAkZXhlIH0pICctLWdldC1pZCcpIC1yZXBsYWNlICdbXjAtOV0nLCAnJwppZiAoLW5vdCAkaWQpIHsgdHJ5IHsgJGlkID0gKChHZXQtQ29udGVudCAtTGl0ZXJhbFBhdGggKEpvaW4tUGF0aCAkZGlyICJwYy1pZC50eHQiKSAtUmF3KSAtcmVwbGFjZSAnW14wLTldJywgJycpIH0gY2F0Y2gge30gfQojIC0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLSBsYXZvcm8gOTA6IFJ1c3REZXNrIGZlcm1vIGUgcmlwaWVnbwpmdW5jdGlvbiBUb2dsaVJ1c3REZXNrIHsKICAjIGNvbWUgaWwgY29tYW5kbzogUnVzdERlc2sgbWVzc28gY29sIHN1byBNU0kgc2kgdG9nbGllIGNvbiBtc2lleGVjIChjb24gIi0tdW5pbnN0YWxsIiBhcHJpcmViYmUgdW5hIGZpbmVzdHJhIGNoZSBkYSBTWVNURU0gbm9uIHZlZGUKICAjIG5lc3N1bm8pOyBzZSBubyBjb24gIi0tdW5pbnN0YWxsIi4gUG9pIHNpIGFzcGV0dGEgY2hlIGlsIHNlcnZpemlvIHNwYXJpc2NhIChhbCBtYXNzaW1vIHVuIG1pbnV0bykKICAkbXNpUmQgPSBAKEdldC1DaGlsZEl0ZW0gLUxpdGVyYWxQYXRoICdIS0xNOlxTT0ZUV0FSRVxNaWNyb3NvZnRcV2luZG93c1xDdXJyZW50VmVyc2lvblxVbmluc3RhbGwnIC1FcnJvckFjdGlvbiBTaWxlbnRseUNvbnRpbnVlIHwgV2hlcmUtT2JqZWN0IHsKICAgICRfLlBTQ2hpbGROYW1lIC1tYXRjaCAnXlx7WzAtOUEtRmEtZi1dezM2fVx9JCcgLWFuZCAkXy5HZXRWYWx1ZSgnV2luZG93c0luc3RhbGxlcicpIC1lcSAxIC1hbmQgJF8uR2V0VmFsdWUoJ0Rpc3BsYXlOYW1lJykgLWVxICdSdXN0RGVzaycgfSB8IEZvckVhY2gtT2JqZWN0IHsgJF8uUFNDaGlsZE5hbWUgfSkKICB0cnkgewogICAgaWYgKCRtc2lSZC5Db3VudCkgeyBmb3JlYWNoICgkZyBpbiAkbXNpUmQpIHsgJHEgPSBTdGFydC1Qcm9jZXNzIC1GaWxlUGF0aCAiJGVudjp3aW5kaXJcU3lzdGVtMzJcbXNpZXhlYy5leGUiIC1Bcmd1bWVudExpc3QgIi94ICRnIC9xbiAvbm9yZXN0YXJ0IFJFQk9PVD1SZWFsbHlTdXBwcmVzcyIgLVBhc3NUaHJ1OyAkbnVsbCA9ICRxLldhaXRGb3JFeGl0KDMwMDAwMCkgfSB9CiAgICBlbHNlIHsgJHEgPSBTdGFydC1Qcm9jZXNzIC1GaWxlUGF0aCAkcmRFeGUgLUFyZ3VtZW50TGlzdCAiLS11bmluc3RhbGwiIC1QYXNzVGhydTsgJG51bGwgPSAkcS5XYWl0Rm9yRXhpdCgxMjAwMDApIH0KICB9IGNhdGNoIHt9CiAgZm9yICgkaSA9IDA7ICRpIC1sdCAzMCAtYW5kIChTZXJ2aXppbyAnUnVzdERlc2snKTsgJGkrKykgeyBTdGFydC1TbGVlcCAtU2Vjb25kcyAyIH0KICByZXR1cm4gLW5vdCAoU2Vydml6aW8gJ1J1c3REZXNrJykKfQpmdW5jdGlvbiBMZWdnaVNlZ25vRmVybW8gewogICMgZGF0YSBkZWwgcGFzc2FnZ2lvIChVVEMpIGRhbCBzZWdubyBsYXNjaWF0byBkYSBjb21hbmRvIG8gTVNJOyAkbnVsbCBzZSBtYW5jYSwgbm9uIGUnIG5vc3RybyBvIG5vbiBzaSBjYXBpc2NlCiAgdHJ5IHsKICAgIGlmICgoQ29sbGVnYW1lbnRvICRzZWdub0Zlcm1vKSAtb3IgLW5vdCAoRmlkYXRhIChTcGxpdC1QYXRoIC1QYXJlbnQgJHNlZ25vRmVybW8pKSAtb3IgLW5vdCAoVGVzdC1QYXRoIC1MaXRlcmFsUGF0aCAkc2Vnbm9GZXJtbykpIHsgcmV0dXJuICRudWxsIH0KICAgICR0ID0gKEdldC1Db250ZW50IC1MaXRlcmFsUGF0aCAkc2Vnbm9GZXJtbyAtUmF3IC1FcnJvckFjdGlvbiBTdG9wKS5UcmltKCkKICAgIGlmICgkdCAtY21hdGNoICdeKFswLTldezR9LVswLTldezJ9LVswLTldezJ9VFswLTldezJ9OlswLTldezJ9OlswLTldezJ9WiknKSB7IHJldHVybiBbZGF0ZXRpbWVdOjpQYXJzZUV4YWN0KCRtYXRjaGVzWzFdLCAieXl5eS1NTS1kZFRISDptbTpzc1oiLCBbR2xvYmFsaXphdGlvbi5DdWx0dXJlSW5mb106OkludmFyaWFudEN1bHR1cmUsIFtHbG9iYWxpemF0aW9uLkRhdGVUaW1lU3R5bGVzXSdBZGp1c3RUb1VuaXZlcnNhbCxBc3N1bWVVbml2ZXJzYWwnKSB9CiAgfSBjYXRjaCB7fQogIHJldHVybiAkbnVsbAp9CmlmICgtbm90ICRyaXBpZWdvIC1hbmQgJGZtT2sgLWFuZCAkcmRGZXJtbykgewogICMgUnVzdERlc2sgZmVybW8gYXBwb3N0YTogc2kgdG9nbGllIGRhbCBnaW9ybm8gZG9wbyAoYWxtZW5vIDIwIG9yZSBkb3BvIGlsIHBhc3NhZ2dpbyksIHNvbG8gc2UgRmFzdG1lZGlhQXNzaXN0ZW56YSBmdW56aW9uYS4gU2VuemEKICAjIHNlZ25vIChvIGNvbiB1bmEgZGF0YSBjaGUgbm9uIHRvcm5hKSBzaSBsYXNjaWEgY29tJ2UnCiAgJHF1YW5kbyA9IExlZ2dpU2Vnbm9GZXJtbwogICRvcmEgPSAoR2V0LURhdGUpLlRvVW5pdmVyc2FsVGltZSgpCiAgaWYgKC1ub3QgJHF1YW5kbyAtb3IgJHF1YW5kbyAtZ3QgJG9yYS5BZGRNaW51dGVzKDEwKSkgeyBTY3JpdmkgIlJ1c3REZXNrIGZlcm1vIHNlbnphIHVuIHNlZ25vIHZhbGlkbyBkZWwgcGFzc2FnZ2lvOiBsbyBsYXNjaW8iIH0KICBlbHNlaWYgKCgkb3JhIC0gJHF1YW5kbykuVG90YWxIb3VycyAtbHQgMjApIHsgU2NyaXZpICJSdXN0RGVzayBmZXJtbyBkYWwgJCgkcXVhbmRvLlRvU3RyaW5nKCdzJykpWjogc2kgdG9nbGllIGRhbCBnaW9ybm8gZG9wbyIgfQogIGVsc2VpZiAoVG9nbGlSdXN0RGVzaykgeyBSZW1vdmUtSXRlbSAtTGl0ZXJhbFBhdGggJHNlZ25vRmVybW8gLUZvcmNlIC1FcnJvckFjdGlvbiBTaWxlbnRseUNvbnRpbnVlOyBTY3JpdmkgIlJ1c3REZXNrIHRvbHRvOiBGYXN0bWVkaWFBc3Npc3RlbnphIGZ1bnppb25hIGRhbCAkKCRxdWFuZG8uVG9TdHJpbmcoJ3MnKSlaIiB9CiAgZWxzZSB7IFNjcml2aSAiUnVzdERlc2sgbm9uIHNpIGUnIGRpc2luc3RhbGxhdG86IHJlc3RhIGZlcm1vIGUgZGlzYXR0aXZhdG8gKHNpIHJpcHJvdmEgYWwgcHJvc3NpbW8gZ2lybykiIH0KfQpmdW5jdGlvbiBDb3BpYUNvbmZpZyB7CiAgIyBjb25maWd1cmF6aW9uZSBkZWwgc2Vydml6aW8gZGkgRmFzdG1lZGlhQXNzaXN0ZW56YSBzdSBSdXN0RGVzayAoc3Rlc3NvIElELCBjaGlhdmUsIHNlcnZlciBlIHBhc3N3b3JkKSwgY29tZSBmYSBpbCBjb21hbmRvIGFsIGNvbnRyYXJpby4KICAjIFNvbG8gbGUgY2FydGVsbGUgZGVpIHNlcnZpemksIG5pZW50ZSBjb2xsZWdhbWVudGkKICBmb3JlYWNoICgkciBpbiBAKCIkZW52OndpbmRpclxTZXJ2aWNlUHJvZmlsZXNcTG9jYWxTZXJ2aWNlXEFwcERhdGFcUm9hbWluZyIsICIkZW52OndpbmRpclxTeXN0ZW0zMlxjb25maWdcc3lzdGVtcHJvZmlsZVxBcHBEYXRhXFJvYW1pbmciKSkgewogICAgJGRhID0gSm9pbi1QYXRoICRyICJGYXN0bWVkaWFBc3Npc3RlbnphXGNvbmZpZyI7ICRhID0gSm9pbi1QYXRoICRyICJSdXN0RGVza1xjb25maWciCiAgICBpZiAoLW5vdCAoVGVzdC1QYXRoIC1MaXRlcmFsUGF0aCAoSm9pbi1QYXRoICRkYSAiRmFzdG1lZGlhQXNzaXN0ZW56YS50b21sIikpKSB7IGNvbnRpbnVlIH0KICAgIGlmICgoQ29sbGVnYW1lbnRvICRyKSAtb3IgKENvbGxlZ2FtZW50byAoSm9pbi1QYXRoICRyICJGYXN0bWVkaWFBc3Npc3RlbnphIikpIC1vciAoQ29sbGVnYW1lbnRvICRkYSkgLW9yIChDb2xsZWdhbWVudG8gKEpvaW4tUGF0aCAkciAiUnVzdERlc2siKSkgLW9yIChDb2xsZWdhbWVudG8gJGEpKSB7IFNjcml2aSAic2FsdG8gJGRhIChjb2xsZWdhbWVudG8gaW5hdHRlc28pIjsgY29udGludWUgfQogICAgdHJ5IHsKICAgICAgTmV3LUl0ZW0gLUl0ZW1UeXBlIERpcmVjdG9yeSAtRm9yY2UgLVBhdGggJGEgfCBPdXQtTnVsbAogICAgICBHZXQtQ2hpbGRJdGVtIC1MaXRlcmFsUGF0aCAkZGEgLUZpbGUgLUZvcmNlIC1FcnJvckFjdGlvbiBTdG9wIHwgV2hlcmUtT2JqZWN0IHsgJF8uTmFtZSAtbGlrZSAnRmFzdG1lZGlhQXNzaXN0ZW56YSoudG9tbCcgLWFuZCAtbm90IChDb2xsZWdhbWVudG8gJF8uRnVsbE5hbWUpIH0gfCBGb3JFYWNoLU9iamVjdCB7CiAgICAgICAgJGYgPSBKb2luLVBhdGggJGEgKCRfLk5hbWUgLXJlcGxhY2UgJ15GYXN0bWVkaWFBc3Npc3RlbnphJywgJ1J1c3REZXNrJykKICAgICAgICBpZiAoQ29sbGVnYW1lbnRvICRmKSB7IFtJTy5GaWxlXTo6RGVsZXRlKCRmKSB9CiAgICAgICAgQ29weS1JdGVtIC1MaXRlcmFsUGF0aCAkXy5GdWxsTmFtZSAtRGVzdGluYXRpb24gJGYgLUZvcmNlIH0KICAgIH0gY2F0Y2ggeyBTY3JpdmkgImNvbmZpZ3VyYXppb25lIG5vbiBjb3BpYXRhIGRhICQoJGRhKTogJCgkXy5FeGNlcHRpb24uTWVzc2FnZSkiIH0KICB9Cn0KZnVuY3Rpb24gQ29sbGVnYW1lbnRpIHsKICAjIHVuIHNvbG8gY29sbGVnYW1lbnRvICJBc3Npc3RlbnphIEZhc3RtZWRpYSIgKERlY2lzaW9uaSA3OC03OSksIG9yYSB2ZXJzbyBSdXN0RGVzayBjb24gbCdpY29uYSBGYXN0bWVkaWE7IHZpYSBxdWVsbGkgbWVzc2kgZGEgUnVzdERlc2sKICB0cnkgewogICAgJHNoID0gTmV3LU9iamVjdCAtQ29tT2JqZWN0IFdTY3JpcHQuU2hlbGw7ICRpY28gPSBKb2luLVBhdGggJGVudjpQcm9ncmFtRGF0YSAiRmFzdG1lZGlhXGZhc3RtZWRpYS5pY28iCiAgICAkbWVudSA9IEpvaW4tUGF0aCAkZW52OlByb2dyYW1EYXRhICJNaWNyb3NvZnRcV2luZG93c1xTdGFydCBNZW51XFByb2dyYW1zIjsgJGRlc2sgPSBKb2luLVBhdGggJGVudjpQVUJMSUMgIkRlc2t0b3AiCiAgICBmb3JlYWNoICgkZCBpbiBAKCRtZW51LCAkZGVzaykpIHsKICAgICAgaWYgKC1ub3QgKFRlc3QtUGF0aCAtTGl0ZXJhbFBhdGggJGQpKSB7IGNvbnRpbnVlIH0KICAgICAgJGwgPSAkc2guQ3JlYXRlU2hvcnRjdXQoKEpvaW4tUGF0aCAkZCAiQXNzaXN0ZW56YSBGYXN0bWVkaWEubG5rIikpOyAkbC5UYXJnZXRQYXRoID0gJHJkRXhlOyAkbC5Bcmd1bWVudHMgPSAiIjsgJGwuV29ya2luZ0RpcmVjdG9yeSA9IChTcGxpdC1QYXRoIC1QYXJlbnQgJHJkRXhlKQogICAgICAkbC5EZXNjcmlwdGlvbiA9ICJBc3Npc3RlbnphIHJlbW90YSBGYXN0bWVkaWEiOyAkbC5JY29uTG9jYXRpb24gPSAkKGlmIChUZXN0LVBhdGggLUxpdGVyYWxQYXRoICRpY28pIHsgIiRpY28sMCIgfSBlbHNlIHsgIiRyZEV4ZSwwIiB9KTsgJGwuU2F2ZSgpCiAgICAgICR2ID0gSm9pbi1QYXRoICRkICJSdXN0RGVzay5sbmsiOyB0cnkgeyBpZiAoKFRlc3QtUGF0aCAtTGl0ZXJhbFBhdGggJHYpIC1hbmQgJHNoLkNyZWF0ZVNob3J0Y3V0KCR2KS5UYXJnZXRQYXRoIC1lcSAkcmRFeGUpIHsgUmVtb3ZlLUl0ZW0gLUxpdGVyYWxQYXRoICR2IC1Gb3JjZSB9IH0gY2F0Y2gge30KICAgIH0KICAgICRjID0gSm9pbi1QYXRoICRtZW51ICJSdXN0RGVzayI7ICR2ID0gSm9pbi1QYXRoICRjICJSdXN0RGVzay5sbmsiCiAgICBpZiAoKFRlc3QtUGF0aCAtTGl0ZXJhbFBhdGggJHYpIC1hbmQgJHNoLkNyZWF0ZVNob3J0Y3V0KCR2KS5UYXJnZXRQYXRoIC1lcSAkcmRFeGUpIHsKICAgICAgUmVtb3ZlLUl0ZW0gLUxpdGVyYWxQYXRoICR2LCAoSm9pbi1QYXRoICRjICJVbmluc3RhbGwgUnVzdERlc2subG5rIikgLUZvcmNlIC1FcnJvckFjdGlvbiBTaWxlbnRseUNvbnRpbnVlCiAgICAgIGlmICgtbm90IEAoR2V0LUNoaWxkSXRlbSAtTGl0ZXJhbFBhdGggJGMgLUZvcmNlIC1FcnJvckFjdGlvbiBTaWxlbnRseUNvbnRpbnVlKS5Db3VudCkgeyBSZW1vdmUtSXRlbSAtTGl0ZXJhbFBhdGggJGMgLUZvcmNlIC1FcnJvckFjdGlvbiBTaWxlbnRseUNvbnRpbnVlIH0KICAgIH0KICB9IGNhdGNoIHsgU2NyaXZpICJjb2xsZWdhbWVudG8gbm9uIHNpc3RlbWF0bzogJCgkXy5FeGNlcHRpb24uTWVzc2FnZSkiIH0KfQpmdW5jdGlvbiBSaWFjY2VuZGkgewogICMgUnVzdERlc2sgYXV0b21hdGljbyBlIGF2dmlhdG8gKHN0ZXNzbyBJRCBlIHNlcnZlciBkaSBGYXN0bWVkaWFBc3Npc3RlbnphKSwgdmFzc29pbyBhbGwnYXZ2aW8gZGkgV2luZG93cywgY29sbGVnYW1lbnRvOyB2aWEgaWwgc2Vnbm8uCiAgIyBGYXN0bWVkaWFBc3Npc3RlbnphIHJlc3RhIGZlcm1vOiBtYWkgZHVlIHByb2dyYW1taSBhY2Nlc2kgY29uIGxvIHN0ZXNzbyBJRAogIFN0b3AtU2VydmljZSAtTmFtZSBGYXN0bWVkaWFBc3Npc3RlbnphIC1Gb3JjZSAtRXJyb3JBY3Rpb24gU2lsZW50bHlDb250aW51ZQogIEdldC1Qcm9jZXNzIC1OYW1lIEZhc3RtZWRpYUFzc2lzdGVuemEgLUVycm9yQWN0aW9uIFNpbGVudGx5Q29udGludWUgfCBTdG9wLVByb2Nlc3MgLUZvcmNlIC1FcnJvckFjdGlvbiBTaWxlbnRseUNvbnRpbnVlCiAgaWYgKFNlcnZpemlvICdGYXN0bWVkaWFBc3Npc3RlbnphJykgewogICAgaWYgKFRlc3QtUGF0aCAtTGl0ZXJhbFBhdGggJGZtKSB7IHRyeSB7IFNldC1TZXJ2aWNlIC1OYW1lIEZhc3RtZWRpYUFzc2lzdGVuemEgLVN0YXJ0dXBUeXBlIERpc2FibGVkIC1FcnJvckFjdGlvbiBTdG9wIH0gY2F0Y2gge30gfQogICAgZWxzZSB7IHRyeSB7ICYgIiRlbnY6d2luZGlyXFN5c3RlbTMyXHNjLmV4ZSIgZGVsZXRlIEZhc3RtZWRpYUFzc2lzdGVuemEgfCBPdXQtTnVsbCB9IGNhdGNoIHt9IH0KICB9CiAgU3RvcC1TZXJ2aWNlIC1OYW1lIFJ1c3REZXNrIC1Gb3JjZSAtRXJyb3JBY3Rpb24gU2lsZW50bHlDb250aW51ZQogIENvcGlhQ29uZmlnCiAgdHJ5IHsgU2V0LVNlcnZpY2UgLU5hbWUgUnVzdERlc2sgLVN0YXJ0dXBUeXBlIEF1dG9tYXRpYyAtRXJyb3JBY3Rpb24gU3RvcCB9IGNhdGNoIHt9CiAgU3RhcnQtU2VydmljZSAtTmFtZSBSdXN0RGVzayAtRXJyb3JBY3Rpb24gU2lsZW50bHlDb250aW51ZQogIGZvciAoJGkgPSAwOyAkaSAtbHQgMTUgLWFuZCAiJCgoU2Vydml6aW8gJ1J1c3REZXNrJykuU3RhdHVzKSIgLW5lICdSdW5uaW5nJzsgJGkrKykgeyBTdGFydC1TbGVlcCAtU2Vjb25kcyAyIH0KICB0cnkgewogICAgaWYgKChUZXN0LVBhdGggLUxpdGVyYWxQYXRoIChTcGxpdC1QYXRoIC1QYXJlbnQgJHJkVmFzc29pbykgLVBhdGhUeXBlIENvbnRhaW5lcikgLWFuZCAtbm90IChUZXN0LVBhdGggLUxpdGVyYWxQYXRoICRyZFZhc3NvaW8pKSB7CiAgICAgICR2ID0gKE5ldy1PYmplY3QgLUNvbU9iamVjdCBXU2NyaXB0LlNoZWxsKS5DcmVhdGVTaG9ydGN1dCgkcmRWYXNzb2lvKTsgJHYuVGFyZ2V0UGF0aCA9ICRyZEV4ZTsgJHYuQXJndW1lbnRzID0gIi0tdHJheSI7ICR2LldvcmtpbmdEaXJlY3RvcnkgPSAoU3BsaXQtUGF0aCAtUGFyZW50ICRyZEV4ZSk7ICR2LlNhdmUoKQogICAgfQogICAgJGZ2ID0gSm9pbi1QYXRoIChTcGxpdC1QYXRoIC1QYXJlbnQgJHJkVmFzc29pbykgIkZhc3RtZWRpYUFzc2lzdGVuemEgVHJheS5sbmsiCiAgICBpZiAoVGVzdC1QYXRoIC1MaXRlcmFsUGF0aCAkZnYpIHsgUmVtb3ZlLUl0ZW0gLUxpdGVyYWxQYXRoICRmdiAtRm9yY2UgLUVycm9yQWN0aW9uIFNpbGVudGx5Q29udGludWUgfQogIH0gY2F0Y2gge30KICBSZW1vdmUtSXRlbSAtTGl0ZXJhbFBhdGggJHNlZ25vRmVybW8gLUZvcmNlIC1FcnJvckFjdGlvbiBTaWxlbnRseUNvbnRpbnVlCiAgIyBsYXZvcm8gOTE6IHNlZ25vIGRlbCByaXBpZWdvIChkYXRhIFVUQyksIHJpc2NyaXR0byBkYSB6ZXJvIGUgc29sbyBuZWxsYSBjYXJ0ZWxsYSBjaGl1c2E6IGFpIGdpcmkgZG9wbyBSdXN0RGVzayByZXN0YSBpbCBwcm9ncmFtbWEgZGVsIFBDCiAgdHJ5IHsgaWYgKEZpZGF0YSAoU3BsaXQtUGF0aCAtUGFyZW50ICRzZWdub1JpcGllZ28pKSB7IFtJTy5GaWxlXTo6RGVsZXRlKCRzZWdub1JpcGllZ28pOyBbSU8uRmlsZV06OldyaXRlQWxsVGV4dCgkc2Vnbm9SaXBpZWdvLCAoR2V0LURhdGUpLlRvVW5pdmVyc2FsVGltZSgpLlRvU3RyaW5nKCd5eXl5LU1NLWRkVEhIOm1tOnNzWicpKSB9IH0gY2F0Y2ggeyBTY3JpdmkgInNlZ25vIGRlbCByaXBpZWdvIG5vbiBzY3JpdHRvOiAkKCRfLkV4Y2VwdGlvbi5NZXNzYWdlKSIgfQogIENvbGxlZ2FtZW50aQp9CmZ1bmN0aW9uIFBhc3N3b3JkIHsKICAjIHBhc3N3b3JkIHBlcm1hbmVudGUgbnVvdmEsIGNvbWUgaWwgY29tYW5kbzogIkRvbmUhIiA9IHNhbHZhdGEgZGFsIHNlcnZpemlvOyBzZSBub24gc2NyaXZlIG5pZW50ZSBzaSBndWFyZGEgaWwgZmlsZSBkZWwgc2Vydml6aW8KICAkY2hhcnMgPSAiQUJDREVGR0hKS0xNTlBRUlNUVVZXWFlaYWJjZGVmZ2hpamttbm9wcXJzdHV2d3h5ejIzNDU2Nzg5Ii5Ub0NoYXJBcnJheSgpCiAgJGIgPSBOZXctT2JqZWN0IGJ5dGVbXSAyMDsgW1NlY3VyaXR5LkNyeXB0b2dyYXBoeS5SYW5kb21OdW1iZXJHZW5lcmF0b3JdOjpDcmVhdGUoKS5HZXRCeXRlcygkYikKICAkcHcgPSAtam9pbiAoJGIgfCBGb3JFYWNoLU9iamVjdCB7ICRjaGFyc1skXyAlICRjaGFycy5MZW5ndGhdIH0pCiAgJGZzID0gQCgiJGVudjp3aW5kaXJcU2VydmljZVByb2ZpbGVzXExvY2FsU2VydmljZVxBcHBEYXRhXFJvYW1pbmdcUnVzdERlc2tcY29uZmlnXFJ1c3REZXNrLnRvbWwiLCAiJGVudjp3aW5kaXJcU3lzdGVtMzJcY29uZmlnXHN5c3RlbXByb2ZpbGVcQXBwRGF0YVxSb2FtaW5nXFJ1c3REZXNrXGNvbmZpZ1xSdXN0RGVzay50b21sIikKICBmb3IgKCRrID0gMDsgJGsgLWx0IDQ7ICRrKyspIHsKICAgIGZvciAoJGkgPSAwOyAkaSAtbHQgMTUgLWFuZCAiJCgoU2Vydml6aW8gJ1J1c3REZXNrJykuU3RhdHVzKSIgLW5lICdSdW5uaW5nJzsgJGkrKykgeyBTdGFydC1TbGVlcCAtU2Vjb25kcyAyIH0KICAgIFN0YXJ0LVNsZWVwIC1TZWNvbmRzICgyICsgMiAqICRrKQogICAgJHByaW1hID0gQCgkZnMgfCBGb3JFYWNoLU9iamVjdCB7ICRpdCA9IEdldC1JdGVtIC1MaXRlcmFsUGF0aCAkXyAtRXJyb3JBY3Rpb24gU2lsZW50bHlDb250aW51ZTsgaWYgKCRpdCkgeyAkaXQuTGFzdFdyaXRlVGltZVV0YyB9IGVsc2UgeyAkbnVsbCB9IH0pCiAgICAkb3V0ID0gTGFuY2lhICRyZEV4ZSAnLS1wYXNzd29yZCcsICRwdwogICAgaWYgKCRvdXQgLW1hdGNoICdEb25lIScpIHsgcmV0dXJuICRwdyB9CiAgICBpZiAoLW5vdCAkb3V0KSB7CiAgICAgIFN0YXJ0LVNsZWVwIC1TZWNvbmRzIDMKICAgICAgJGRvcG8gPSBAKCRmcyB8IEZvckVhY2gtT2JqZWN0IHsgJGl0ID0gR2V0LUl0ZW0gLUxpdGVyYWxQYXRoICRfIC1FcnJvckFjdGlvbiBTaWxlbnRseUNvbnRpbnVlOyBpZiAoJGl0KSB7ICRpdC5MYXN0V3JpdGVUaW1lVXRjIH0gZWxzZSB7ICRudWxsIH0gfSkKICAgICAgZm9yICgkaiA9IDA7ICRqIC1sdCAkZnMuQ291bnQ7ICRqKyspIHsgaWYgKCRkb3BvWyRqXSAtYW5kICRkb3BvWyRqXSAtbmUgJHByaW1hWyRqXSkgeyByZXR1cm4gJHB3IH0gfQogICAgfQogICAgU2NyaXZpICJwYXNzd29yZCBub24gc2FsdmF0YSBkYSBSdXN0RGVzayAoJG91dCksIHJpcHJvdm8iCiAgfQogIHJldHVybiAiIgp9CmZ1bmN0aW9uIFJpcGllZ28oJHBlcmNoZSwgJHVmZikgewogICMgUnVzdERlc2sgdWZmaWNpYWxlIGFsIHBvc3RvIGRpIEZhc3RtZWRpYUFzc2lzdGVuemE6IHJpYWNjZXNvIHNlIGMnZScsIHNlIG5vIGluc3RhbGxhdG8gKHNvbG8gY29uIHZlcnNpb25lIGUgaW1wcm9udGUgZGFsbGEgY29uc29sZSwKICAjIGRhbCBzaXRvIHVmZmljaWFsZSBkaSBSdXN0RGVzaywgZmlybWEgZGkgV2luZG93cyB2YWxpZGEpLiBSZXN0aXR1aXNjZSBpbCBtb3Rpdm8gcGVyIGxhIGNvbnNvbGUKICAkbW90aXZvID0gIlJ1c3REZXNrIHVmZmljaWFsZSByaW1lc3NvIGRhbCBjb250cm9sbG8gZGVsIFBDIGFsIHBvc3RvIGRpIEZhc3RtZWRpYUFzc2lzdGVuemEsIHByb2JhYmlsbWVudGUgdG9sdG8gZGFsbCdhbnRpdmlydXM6IGFnZ2l1bmdlcmUgbGEgcmVnb2xhIEthc3BlcnNreSAoZG9jcy9rYXNwZXJza3kubWQpIGUgcmlsYW5jaWFyZSBpbCBjb21hbmRvLiBNb3Rpdm86ICRwZXJjaGUiCiAgU2NyaXZpICRtb3Rpdm8KICBpZiAoLW5vdCAoVGVzdC1QYXRoIC1MaXRlcmFsUGF0aCAkcmRFeGUpKSB7CiAgICAkdiA9ICIkKCR1ZmYudmVyc2lvbmUpIgogICAgaWYgKCR2IC1jbm90bWF0Y2ggJ15bMC05XXsxLDN9XC5bMC05XXsxLDN9XC5bMC05XXsxLDN9XHonKSB7IHJldHVybiAiJG1vdGl2bzsgUnVzdERlc2sgbm9uIGluc3RhbGxhdG86IGxhIGNvbnNvbGUgbm9uIGhhIGRhdG8gbGEgdmVyc2lvbmUiIH0KICAgICRub21lID0gInJ1c3RkZXNrLSR2LXg4Nl82NC5leGUiOyAkYXR0ZXNvID0gIiQoJHVmZi5pbXByb250ZS4kbm9tZSkiCiAgICBpZiAoJGF0dGVzbyAtY25vdG1hdGNoICdeWzAtOWEtZkEtRl17NjR9XHonKSB7IHJldHVybiAiJG1vdGl2bzsgUnVzdERlc2sgbm9uIGluc3RhbGxhdG86IGltcHJvbnRhIG1hbmNhbnRlIiB9CiAgICAkYWdnID0gSm9pbi1QYXRoICRkaXIgImFnZ2lvcm5hbWVudG8iOyBOZXctSXRlbSAtSXRlbVR5cGUgRGlyZWN0b3J5IC1Gb3JjZSAtUGF0aCAkYWdnIHwgT3V0LU51bGwKICAgICRlbnY6VEVNUCA9ICRhZ2c7ICRlbnY6VE1QID0gJGFnZyAgICMgY29tZSBwZXIgbCdhZ2dpb3JuYW1lbnRvOiBDOlxXaW5kb3dzXFRlbXAgbGEgc2NyaXZvbm8gYW5jaGUgZ2xpIHV0ZW50aQogICAgJGYgPSBKb2luLVBhdGggJGFnZyAkbm9tZQogICAgUmVtb3ZlLUl0ZW0gLUxpdGVyYWxQYXRoICRmIC1Gb3JjZSAtRXJyb3JBY3Rpb24gU2lsZW50bHlDb250aW51ZQogICAgdHJ5IHsgSW52b2tlLVdlYlJlcXVlc3QgLVVyaSAiaHR0cHM6Ly9naXRodWIuY29tL3J1c3RkZXNrL3J1c3RkZXNrL3JlbGVhc2VzL2Rvd25sb2FkLyR2LyRub21lIiAtT3V0RmlsZSAkZiAtVXNlQmFzaWNQYXJzaW5nIC1UaW1lb3V0U2VjIDYwMCB9IGNhdGNoIHsgcmV0dXJuICIkbW90aXZvOyBSdXN0RGVzayBub24gaW5zdGFsbGF0bzogZG93bmxvYWQgbm9uIHJpdXNjaXRvIiB9CiAgICBpZiAoKEdldC1GaWxlSGFzaCAtTGl0ZXJhbFBhdGggJGYgLUFsZ29yaXRobSBTSEEyNTYpLkhhc2ggLW5lICRhdHRlc28uVG9VcHBlcigpKSB7IFJlbW92ZS1JdGVtIC1MaXRlcmFsUGF0aCAkZiAtRm9yY2UgLUVycm9yQWN0aW9uIFNpbGVudGx5Q29udGludWU7IHJldHVybiAiJG1vdGl2bzsgUnVzdERlc2sgbm9uIGluc3RhbGxhdG86IGltcHJvbnRhIGRpdmVyc2EiIH0KICAgICRmaXJtYSA9IEdldC1BdXRoZW50aWNvZGVTaWduYXR1cmUgLUxpdGVyYWxQYXRoICRmCiAgICBpZiAoJGZpcm1hLlN0YXR1cyAtbmUgJ1ZhbGlkJykgeyBSZW1vdmUtSXRlbSAtTGl0ZXJhbFBhdGggJGYgLUZvcmNlIC1FcnJvckFjdGlvbiBTaWxlbnRseUNvbnRpbnVlOyByZXR1cm4gIiRtb3Rpdm87IFJ1c3REZXNrIG5vbiBpbnN0YWxsYXRvOiBmaXJtYSBub24gdmFsaWRhICgkKCRmaXJtYS5TdGF0dXMpKSIgfQogICAgQ29waWFDb25maWcgICAjIHByaW1hIGRlbGwnaW5zdGFsbGF6aW9uZTogUnVzdERlc2sgcGFydGUgZ2lhJyBjb24gbCdJRCBlIGlsIHNlcnZlciBkaSBGYXN0bWVkaWFBc3Npc3RlbnphCiAgICBTY3JpdmkgImluc3RhbGxvICRub21lIChmaXJtYXRvIGRhICQoJGZpcm1hLlNpZ25lckNlcnRpZmljYXRlLlN1YmplY3QpKSIKICAgICRwciA9IFN0YXJ0LVByb2Nlc3MgLUZpbGVQYXRoICRmIC1Bcmd1bWVudExpc3QgIi0tc2lsZW50LWluc3RhbGwiIC1QYXNzVGhydQogICAgZm9yICgkaSA9IDA7ICRpIC1sdCA5MDsgJGkrKykgewogICAgICBTdGFydC1TbGVlcCAtU2Vjb25kcyAyCiAgICAgIGlmICgtbm90ICRwci5IYXNFeGl0ZWQpIHsgY29udGludWUgfQogICAgICBpZiAoLW5vdCBAKEdldC1DaW1JbnN0YW5jZSBXaW4zMl9Qcm9jZXNzIC1GaWx0ZXIgIk5hbWUgTElLRSAncnVzdGRlc2slJyIgLUVycm9yQWN0aW9uIFNpbGVudGx5Q29udGludWUgfCBXaGVyZS1PYmplY3QgeyAiJCgkXy5Db21tYW5kTGluZSkiIC1tYXRjaCAnLS1zaWxlbnQtaW5zdGFsbCcgfSkuQ291bnQgLWFuZCAoVGVzdC1QYXRoIC1MaXRlcmFsUGF0aCAkcmRFeGUpIC1hbmQgKChTZXJ2aXppbyAnUnVzdERlc2snKSAtb3IgJGkgLWdlIDEwKSkgeyBicmVhayB9CiAgICB9CiAgICBSZW1vdmUtSXRlbSAtTGl0ZXJhbFBhdGggJGYgLUZvcmNlIC1FcnJvckFjdGlvbiBTaWxlbnRseUNvbnRpbnVlCiAgICBpZiAoLW5vdCAoVGVzdC1QYXRoIC1MaXRlcmFsUGF0aCAkcmRFeGUpKSB7IHJldHVybiAiJG1vdGl2bzsgUnVzdERlc2sgbm9uIGluc3RhbGxhdG86IGluc3RhbGxhemlvbmUgbm9uIHJpdXNjaXRhIiB9CiAgfQogIGlmICgtbm90IChTZXJ2aXppbyAnUnVzdERlc2snKSkgewogICAgdHJ5IHsgTmV3LVNlcnZpY2UgLU5hbWUgUnVzdERlc2sgLUJpbmFyeVBhdGhOYW1lICJgIiRyZEV4ZWAiIC0tc2VydmljZSIgLURpc3BsYXlOYW1lICJSdXN0RGVzayBTZXJ2aWNlIiAtU3RhcnR1cFR5cGUgQXV0b21hdGljIHwgT3V0LU51bGwgfSBjYXRjaCB7IFNjcml2aSAic2Vydml6aW8gUnVzdERlc2sgbm9uIGNyZWF0bzogJCgkXy5FeGNlcHRpb24uTWVzc2FnZSkiIH0KICB9CiAgUmlhY2NlbmRpCiAgJHNjcmlwdDpwd051b3ZhID0gUGFzc3dvcmQKICAkaWRSID0gIiIKICBmb3IgKCRpID0gMDsgJGkgLWx0IDE1IC1hbmQgLW5vdCAkaWRSOyAkaSsrKSB7IFN0YXJ0LVNsZWVwIC1TZWNvbmRzIDI7ICRpZFIgPSAoTGFuY2lhICRyZEV4ZSAnLS1nZXQtaWQnKSAtcmVwbGFjZSAnW14wLTldJywgJycgfQogIGlmICgkaWRSIC1hbmQgJGlkIC1hbmQgJGlkUiAtbmUgJGlkKSB7ICRzY3JpcHQ6cHdOdW92YSA9ICIiOyByZXR1cm4gIiRtb3Rpdm87IGF0dGVuemlvbmU6IFJ1c3REZXNrIGhhIHVuIGFsdHJvIElEICgkaWQsIG9yYSAkaWRSKSIgfQogIGlmICgtbm90ICRzY3JpcHQ6cHdOdW92YSkgeyByZXR1cm4gIiRtb3Rpdm87IFJ1c3REZXNrIGFjY2VzbyBtYSBsYSBwYXNzd29yZCBub24gZScgc3RhdGEgc2FsdmF0YSIgfQogIHJldHVybiAkbW90aXZvCn0KJHB3TnVvdmEgPSAiIgokbW90aXZvUmlwaWVnbyA9ICIiCmlmICgkcmlwaWVnbyAtYW5kIChUZXN0LVBhdGggLUxpdGVyYWxQYXRoICRyZEV4ZSkpIHsKICAjIHByaW1hIGRpIHR1dHRvLCBhbmNoZSBzZW56YSBjb25zb2xlOiBSdXN0RGVzayByaWFjY2VzbyBzdWJpdG8gKGluc3RhbGxhcmxvIGludmVjZSBzZXJ2ZSBsYSB2ZXJzaW9uZSBkYWxsYSBjb25zb2xlKQogICRtb3Rpdm9SaXBpZWdvID0gUmlwaWVnbyAkcmlwaWVnbyAkbnVsbAogICRleGUgPSAkcmRFeGUKfQpmdW5jdGlvbiBWZXJzaW9uZVJEIHsgdHJ5IHsgJHYgPSAoR2V0LUl0ZW0gLUxpdGVyYWxQYXRoICRleGUpLlZlcnNpb25JbmZvLlByb2R1Y3RWZXJzaW9uOyBpZiAoIiR2IiAtY21hdGNoICdeWzAtOV17MSwzfVwuWzAtOV17MSwzfVwuWzAtOV17MSwzfScpIHsgcmV0dXJuICRtYXRjaGVzWzBdIH0gfSBjYXRjaCB7fTsgcmV0dXJuICIiIH0KJHZlclJEID0gVmVyc2lvbmVSRAokbXNpID0gJGZhbHNlCnRyeSB7ICRrID0gR2V0LUl0ZW1Qcm9wZXJ0eSAnSEtMTTpcU09GVFdBUkVcTWljcm9zb2Z0XFdpbmRvd3NcQ3VycmVudFZlcnNpb25cVW5pbnN0YWxsXFJ1c3REZXNrJyAtRXJyb3JBY3Rpb24gU3RvcDsgJG1zaSA9ICgkay5XaW5kb3dzSW5zdGFsbGVyIC1lcSAxKSB9IGNhdGNoIHt9CiRpbmZvID0gQHt9CiMgaW5mb3JtYXppb25pIGRlbCBQQyBwZXIgbGEgc2NoZWRhIGluIGNvbnNvbGUgKHNvbGEgbGV0dHVyYTogaGFyZHdhcmUsIHNpc3RlbWEsIGxpY2VuemUsIGRpc2NoaTsgbmllbnRlIGZpbGUgcGVyc29uYWxpKQp0cnkgeyAkY3MgPSBHZXQtQ2ltSW5zdGFuY2UgV2luMzJfQ29tcHV0ZXJTeXN0ZW07ICRpbmZvLnByb2R1dHRvcmUgPSAiJCgkY3MuTWFudWZhY3R1cmVyKSI7ICRpbmZvLm1vZGVsbG8gPSAiJCgkY3MuTW9kZWwpIjsgJGluZm8ucmFtID0gIiQoW21hdGhdOjpSb3VuZCgkY3MuVG90YWxQaHlzaWNhbE1lbW9yeS8xR0IsMSkpIEdCIjsgJGluZm8uZG9taW5pbyA9ICIkKCRjcy5Eb21haW4pIiB9IGNhdGNoIHt9CnRyeSB7ICRpbmZvLnNlcmlhbGUgPSAiJCgoR2V0LUNpbUluc3RhbmNlIFdpbjMyX0JJT1MpLlNlcmlhbE51bWJlcikiIH0gY2F0Y2gge30KdHJ5IHsgJG9zID0gR2V0LUNpbUluc3RhbmNlIFdpbjMyX09wZXJhdGluZ1N5c3RlbTsgJGluZm8uc2lzdGVtYSA9ICIkKCRvcy5DYXB0aW9uKSI7ICRpbmZvLnZlcnNpb25lID0gIiQoJG9zLlZlcnNpb24pIGJ1aWxkICQoJG9zLkJ1aWxkTnVtYmVyKSIKICAgICAgJGluZm8uaW5zdGFsbGF0byA9ICRvcy5JbnN0YWxsRGF0ZS5Ub1N0cmluZygnZGQvTU0veXl5eScpOyAkaW5mby5hdnZpbyA9ICRvcy5MYXN0Qm9vdFVwVGltZS5Ub1N0cmluZygnZGQvTU0veXl5eSBISDptbScpIH0gY2F0Y2gge30KdHJ5IHsgJGR2ID0gKEdldC1JdGVtUHJvcGVydHkgJ0hLTE06XFNPRlRXQVJFXE1pY3Jvc29mdFxXaW5kb3dzIE5UXEN1cnJlbnRWZXJzaW9uJykuRGlzcGxheVZlcnNpb247IGlmICgkZHYpIHsgJGluZm8udmVyc2lvbmUgPSAiJGR2ICgkKCRpbmZvLnZlcnNpb25lKSkiIH0gfSBjYXRjaCB7fQp0cnkgeyAkaW5mby5jcHUgPSAiJCgoR2V0LUNpbUluc3RhbmNlIFdpbjMyX1Byb2Nlc3NvciB8IFNlbGVjdC1PYmplY3QgLUZpcnN0IDEpLk5hbWUpIi5UcmltKCkgfSBjYXRjaCB7fQp0cnkgeyAkaW5mby5kaXNjaGkgPSAoQChHZXQtQ2ltSW5zdGFuY2UgV2luMzJfTG9naWNhbERpc2sgLUZpbHRlciAiRHJpdmVUeXBlPTMiIHwgRm9yRWFjaC1PYmplY3QgeyAiJCgkXy5EZXZpY2VJRCkgJChbbWF0aF06OlJvdW5kKCRfLkZyZWVTcGFjZS8xR0IpKSBHQiBsaWJlcmkgc3UgJChbbWF0aF06OlJvdW5kKCRfLlNpemUvMUdCKSkgR0IiIH0pIC1qb2luICc7ICcpIH0gY2F0Y2gge30KJHN0YXRvTGljID0gQCgnbm9uIGF0dGl2YXRvJywgJ2F0dGl2YXRvJywgJ3BlcmlvZG8gZGkgcHJvdmEnLCAncGVyaW9kbyBkaSB0b2xsZXJhbnphJywgJ25vbiBvcmlnaW5hbGUnLCAnZGEgYXR0aXZhcmUnLCAndG9sbGVyYW56YSBlc3Rlc2EnKQp0cnkgewogICRsaWMgPSBAKEdldC1DaW1JbnN0YW5jZSBTb2Z0d2FyZUxpY2Vuc2luZ1Byb2R1Y3QgLUZpbHRlciAiUGFydGlhbFByb2R1Y3RLZXkgSVMgTk9UIE5VTEwiKQogICR3ID0gJGxpYyB8IFdoZXJlLU9iamVjdCB7ICRfLkFwcGxpY2F0aW9uSUQgLWVxICc1NWM5MjczNC1kNjgyLTRkNzEtOTgzZS1kNmVjM2YxNjA1OWYnIH0gfCBTZWxlY3QtT2JqZWN0IC1GaXJzdCAxCiAgaWYgKCR3KSB7ICRpbmZvLmxpY2VuemFfd2luZG93cyA9ICIkKCRzdGF0b0xpY1tbaW50XSR3LkxpY2Vuc2VTdGF0dXNdKSDCtyAkKCgkdy5EZXNjcmlwdGlvbiAtc3BsaXQgJywnKVsxXSkgwrcgY2hpYXZlIOKApiQoJHcuUGFydGlhbFByb2R1Y3RLZXkpIi5UcmltKCkgfQogICRvID0gQCgkbGljIHwgV2hlcmUtT2JqZWN0IHsgJF8uQXBwbGljYXRpb25JRCAtZXEgJzBmZjFjZTE1LWE5ODktNDc5ZC1hZjQ2LWYyNzVjNjM3MDY2MycgfSB8IEZvckVhY2gtT2JqZWN0IHsgIiQoKCRfLk5hbWUgLXNwbGl0ICcsJylbMF0pOiAkKCRzdGF0b0xpY1tbaW50XSRfLkxpY2Vuc2VTdGF0dXNdKSDCtyBjaGlhdmUg4oCmJCgkXy5QYXJ0aWFsUHJvZHVjdEtleSkiIH0pCiAgaWYgKCRvLkNvdW50KSB7ICRpbmZvLmxpY2VuemFfb2ZmaWNlID0gKCRvIC1qb2luICc7ICcpIH0KfSBjYXRjaCB7fQp0cnkgeyAkYzJyID0gR2V0LUl0ZW1Qcm9wZXJ0eSAnSEtMTTpcU09GVFdBUkVcTWljcm9zb2Z0XE9mZmljZVxDbGlja1RvUnVuXENvbmZpZ3VyYXRpb24nIC1FcnJvckFjdGlvbiBTdG9wCiAgICAgICRpbmZvLm9mZmljZSA9ICIkKCRjMnIuUHJvZHVjdFJlbGVhc2VJZHMpICQoJGMyci5WZXJzaW9uVG9SZXBvcnQpIi5UcmltKCkgfSBjYXRjaCB7fQp0cnkgeyAkYXYgPSBAKEdldC1DaW1JbnN0YW5jZSAtTmFtZXNwYWNlIHJvb3QvU2VjdXJpdHlDZW50ZXIyIC1DbGFzc05hbWUgQW50aVZpcnVzUHJvZHVjdCAtRXJyb3JBY3Rpb24gU3RvcCB8IEZvckVhY2gtT2JqZWN0IHsgJF8uZGlzcGxheU5hbWUgfSk7IGlmICgkYXYuQ291bnQpIHsgJGluZm8uYW50aXZpcnVzID0gKCRhdiAtam9pbiAnLCAnKSB9IH0gY2F0Y2gge30KdHJ5IHsgJGhmID0gR2V0LUhvdEZpeCB8IFdoZXJlLU9iamVjdCB7ICRfLkluc3RhbGxlZE9uIH0gfCBTb3J0LU9iamVjdCBJbnN0YWxsZWRPbiAtRGVzY2VuZGluZyB8IFNlbGVjdC1PYmplY3QgLUZpcnN0IDE7IGlmICgkaGYpIHsgJGluZm8udWx0aW1vX2FnZ2lvcm5hbWVudG8gPSAiJCgkaGYuSG90Rml4SUQpIGRlbCAkKCRoZi5JbnN0YWxsZWRPbi5Ub1N0cmluZygnZGQvTU0veXl5eScpKSIgfSB9IGNhdGNoIHt9CnRyeSB7ICRpbmZvLmlwID0gKEAoR2V0LU5ldElQQWRkcmVzcyAtQWRkcmVzc0ZhbWlseSBJUHY0IC1FcnJvckFjdGlvbiBTdG9wIHwgV2hlcmUtT2JqZWN0IHsgJF8uSVBBZGRyZXNzIC1ub3RsaWtlICcxMjcuKicgLWFuZCAkXy5JUEFkZHJlc3MgLW5vdGxpa2UgJzE2OS4yNTQuKicgfSB8IEZvckVhY2gtT2JqZWN0IHsgJF8uSVBBZGRyZXNzIH0pIC1qb2luICcsICcpIH0gY2F0Y2gge30KCiMgaW4gcGl1JyByaXNwZXR0byBhbCBjb21hbmRvOiBzdGF0byBkZWxsJ2FudGl2aXJ1cywgYWdnaW9ybmFtZW50aSBtYW5jYW50aSwgQml0TG9ja2VyLCBhbW1pbmlzdHJhdG9yaSwgcHJvZ3JhbW1pCnRyeSB7CiAgJHN0ID0gQChHZXQtQ2ltSW5zdGFuY2UgLU5hbWVzcGFjZSByb290L1NlY3VyaXR5Q2VudGVyMiAtQ2xhc3NOYW1lIEFudGlWaXJ1c1Byb2R1Y3QgLUVycm9yQWN0aW9uIFN0b3AgfCBGb3JFYWNoLU9iamVjdCB7CiAgICAkaCA9ICd7MDp4Nn0nIC1mIFtpbnRdJF8ucHJvZHVjdFN0YXRlCiAgICAkb24gPSBAKCcxMCcsICcxMScpIC1jb250YWlucyAkaC5TdWJzdHJpbmcoMiwgMik7ICRhZ2cgPSAkaC5TdWJzdHJpbmcoNCwgMikgLWVxICcwMCcKICAgICIkKCRfLmRpc3BsYXlOYW1lKTogIiArICQoaWYgKC1ub3QgJG9uKSB7ICdzcGVudG8nIH0gZWxzZWlmICgtbm90ICRhZ2cpIHsgJ25vbiBhZ2dpb3JuYXRvJyB9IGVsc2UgeyAnYXR0aXZvIGUgYWdnaW9ybmF0bycgfSkgfSkKICBpZiAoJHN0LkNvdW50KSB7CiAgICBpZiAoJHN0IC1tYXRjaCAnYXR0aXZvIGUgYWdnaW9ybmF0bycpIHsgJGluZm8uYW50aXZpcnVzX3N0YXRvID0gImF0dGl2byBlIGFnZ2lvcm5hdG8gKCIgKyAoJHN0IC1qb2luICc7ICcpICsgIikiIH0KICAgIGVsc2VpZiAoJHN0IC1tYXRjaCAnbm9uIGFnZ2lvcm5hdG8nKSB7ICRpbmZvLmFudGl2aXJ1c19zdGF0byA9ICJub24gYWdnaW9ybmF0byAoIiArICgkc3QgLWpvaW4gJzsgJykgKyAiKSIgfQogICAgZWxzZSB7ICRpbmZvLmFudGl2aXJ1c19zdGF0byA9ICJzcGVudG8gKCIgKyAoJHN0IC1qb2luICc7ICcpICsgIikiIH0KICB9Cn0gY2F0Y2gge30KdHJ5IHsKICAkcmljZXJjYSA9IChOZXctT2JqZWN0IC1Db21PYmplY3QgTWljcm9zb2Z0LlVwZGF0ZS5TZXNzaW9uKS5DcmVhdGVVcGRhdGVTZWFyY2hlcigpLlNlYXJjaCgiSXNJbnN0YWxsZWQ9MCBhbmQgSXNIaWRkZW49MCBhbmQgVHlwZT0nU29mdHdhcmUnIikKICAkbiA9ICRyaWNlcmNhLlVwZGF0ZXMuQ291bnQ7ICR0aXQgPSBAKCkKICBmb3IgKCRpID0gMDsgJGkgLWx0IFttYXRoXTo6TWluKCRuLCA1KTsgJGkrKykgeyAkdGl0ICs9ICRyaWNlcmNhLlVwZGF0ZXMuSXRlbSgkaSkuVGl0bGUgfQogICRpbmZvLmFnZ2lvcm5hbWVudGlfbWFuY2FudGkgPSAkKGlmICgkbikgeyAiJCgkbik6ICIgKyAoJHRpdCAtam9pbiAnOyAnKSB9IGVsc2UgeyAibmVzc3VubyIgfSkKfSBjYXRjaCB7fQp0cnkgewogICRibCA9IEAoR2V0LUNpbUluc3RhbmNlIC1OYW1lc3BhY2Ugcm9vdC9jaW12Mi9TZWN1cml0eS9NaWNyb3NvZnRWb2x1bWVFbmNyeXB0aW9uIC1DbGFzc05hbWUgV2luMzJfRW5jcnlwdGFibGVWb2x1bWUgLUVycm9yQWN0aW9uIFN0b3AgfCBXaGVyZS1PYmplY3QgeyAkXy5Ecml2ZUxldHRlciB9IHwgRm9yRWFjaC1PYmplY3QgeyAiJCgkXy5Ecml2ZUxldHRlcikgIiArICQoaWYgKCRfLlByb3RlY3Rpb25TdGF0dXMgLWVxIDEpIHsgJ2NpZnJhdG8nIH0gZWxzZSB7ICdub24gY2lmcmF0bycgfSkgfSkKICBpZiAoJGJsLkNvdW50KSB7ICRpbmZvLmJpdGxvY2tlciA9ICgkYmwgLWpvaW4gJzsgJykgfQp9IGNhdGNoIHt9CnRyeSB7ICRpbmZvLmFkbWluX2xvY2FsaSA9IChAKEdldC1Mb2NhbEdyb3VwTWVtYmVyIC1TSUQgJ1MtMS01LTMyLTU0NCcgLUVycm9yQWN0aW9uIFN0b3AgfCBGb3JFYWNoLU9iamVjdCB7ICRfLk5hbWUgfSkgLWpvaW4gJywgJykgfSBjYXRjaCB7CiAgdHJ5IHsKICAgICRnID0gKE5ldy1PYmplY3QgU2VjdXJpdHkuUHJpbmNpcGFsLlNlY3VyaXR5SWRlbnRpZmllciAnUy0xLTUtMzItNTQ0JykuVHJhbnNsYXRlKFtTZWN1cml0eS5QcmluY2lwYWwuTlRBY2NvdW50XSkuVmFsdWUuU3BsaXQoJ1wnKVstMV0KICAgICRpbmZvLmFkbWluX2xvY2FsaSA9IChAKChbQURTSV0iV2luTlQ6Ly8uLyRnLGdyb3VwIikucHNiYXNlLkludm9rZSgnTWVtYmVycycpIHwgRm9yRWFjaC1PYmplY3QgeyAkXy5HZXRUeXBlKCkuSW52b2tlTWVtYmVyKCdOYW1lJywgJ0dldFByb3BlcnR5JywgJG51bGwsICRfLCAkbnVsbCkgfSkgLWpvaW4gJywgJykKICB9IGNhdGNoIHt9Cn0KJHByb2cgPSBAKCkKZm9yZWFjaCAoJGNoaWF2ZSBpbiBAKCdIS0xNOlxTT0ZUV0FSRVxNaWNyb3NvZnRcV2luZG93c1xDdXJyZW50VmVyc2lvblxVbmluc3RhbGxcKicsICdIS0xNOlxTT0ZUV0FSRVxXT1c2NDMyTm9kZVxNaWNyb3NvZnRcV2luZG93c1xDdXJyZW50VmVyc2lvblxVbmluc3RhbGxcKicpKSB7CiAgJHByb2cgKz0gQChHZXQtSXRlbVByb3BlcnR5ICRjaGlhdmUgLUVycm9yQWN0aW9uIFNpbGVudGx5Q29udGludWUgfCBXaGVyZS1PYmplY3QgeyAkXy5EaXNwbGF5TmFtZSAtYW5kIC1ub3QgJF8uU3lzdGVtQ29tcG9uZW50IC1hbmQgLW5vdCAkXy5QYXJlbnRLZXlOYW1lIH0gfCBGb3JFYWNoLU9iamVjdCB7ICgiJCgkXy5EaXNwbGF5TmFtZSkgJCgkXy5EaXNwbGF5VmVyc2lvbikiKS5UcmltKCkgfSkKfQokcHJvZyA9IEAoJHByb2cgfCBTb3J0LU9iamVjdCAtVW5pcXVlIHwgU2VsZWN0LU9iamVjdCAtRmlyc3QgNTAwKQpmdW5jdGlvbiBNYW5kYSgkY29ycG8pIHsKICAkaiA9ICRjb3JwbyB8IENvbnZlcnRUby1Kc29uIC1EZXB0aCA0IC1Db21wcmVzcwogIHJldHVybiBJbnZva2UtUmVzdE1ldGhvZCAtTWV0aG9kIFBvc3QgLVVyaSAiJG1hc3Rlci9hcGkvcGMvZ2lybyIgLUNvbnRlbnRUeXBlICJhcHBsaWNhdGlvbi9qc29uOyBjaGFyc2V0PXV0Zi04IiAtQm9keSAoW1RleHQuRW5jb2RpbmddOjpVVEY4LkdldEJ5dGVzKCRqKSkgLVRpbWVvdXRTZWMgMTIwCn0KJGNvcnBvID0gQHsgc2VkZSA9ICRzZWRlOyBnaXJvID0gJGdpcm9WZXI7IGlkID0gJGlkOyBzZWdyZXRvID0gJHNlZzsgc2lzdGVtYSA9ICd3aW5kb3dzJzsgdmVyc2lvbmUgPSAkdmVyUkQ7IGZvcm1hdG8gPSAkKGlmICgkbXNpKSB7ICdtc2knIH0gZWxzZSB7ICdleGUnIH0pOyBwcm9ncmFtbWEgPSAkKGlmICgkY29uTWFyY2hpbykgeyAnRmFzdG1lZGlhQXNzaXN0ZW56YScgfSBlbHNlIHsgJ1J1c3REZXNrJyB9KTsgcmVsZWFzZSA9ICRyZWxGbTsgaW5mbyA9ICRpbmZvOyBwcm9ncmFtbWkgPSAkcHJvZyB9CiMgbGF2b3JvIDkwOiBjb2wgcmlwaWVnbyBsYSBjb25zb2xlIHJpY2V2ZSBpbCBtb3Rpdm8gKHJpZ2EgaW4gIkluc3RhbGxhemlvbmkgbm9uIHJpdXNjaXRlIikgZSBsYSBwYXNzd29yZCBudW92YSBkaSBSdXN0RGVzazsgc2UgUnVzdERlc2sKIyBub24gYydlcmEgY2hpZWRlIHZlcnNpb25lIGUgaW1wcm9udGUgcGVyIGluc3RhbGxhcmxvIChyaXNwb3N0YSAidWZmaWNpYWxlIikKaWYgKCRtb3Rpdm9SaXBpZWdvKSB7ICRjb3Jwby5yaXBpZWdvID0gQHsgbW90aXZvID0gJG1vdGl2b1JpcGllZ287IHBhc3N3b3JkID0gJHB3TnVvdmEgfSB9IGVsc2VpZiAoJHJpcGllZ28pIHsgJGNvcnBvLnVmZmljaWFsZSA9ICR0cnVlIH0KdHJ5IHsKICAkcmlzcCA9IE1hbmRhICRjb3Jwbwp9IGNhdGNoIHsgU2NyaXZpICJjb25zb2xlIG5vbiByYWdnaXVuZ2liaWxlIG8gcmljaGllc3RhIHJpZml1dGF0YTogJCgkXy5FeGNlcHRpb24uTWVzc2FnZSkgJCgkXy5FcnJvckRldGFpbHMuTWVzc2FnZSkiOyByZXR1cm4gfQppZiAoJHJpcGllZ28gLWFuZCAtbm90ICRtb3Rpdm9SaXBpZWdvKSB7CiAgIyBSdXN0RGVzayBub24gYydlcmEgKHBhc3NhZ2dpbyBmYXR0byBwcmltYSBkZWwgbGF2b3JvIDkwLCBvIGdpYScgdG9sdG8pOiBzaSBpbnN0YWxsYSBjb24gdmVyc2lvbmUgZSBpbXByb250ZSBkZWxsYSBjb25zb2xlCiAgJG1vdGl2b1JpcGllZ28gPSBSaXBpZWdvICRyaXBpZWdvICRyaXNwLnVmZmljaWFsZQogIHRyeSB7IE1hbmRhIEB7IHNlZGUgPSAkc2VkZTsgZ2lybyA9ICRnaXJvVmVyOyBpZCA9ICRpZDsgc2VncmV0byA9ICRzZWc7IHNpc3RlbWEgPSAnd2luZG93cyc7IHZlcnNpb25lID0gKFZlcnNpb25lUkQpOyBwcm9ncmFtbWEgPSAnUnVzdERlc2snOyByaXBpZWdvID0gQHsgbW90aXZvID0gJG1vdGl2b1JpcGllZ287IHBhc3N3b3JkID0gJHB3TnVvdmEgfSB9IHwgT3V0LU51bGwgfSBjYXRjaCB7IFNjcml2aSAiY29uc29sZSBub24gcmFnZ2l1bmdpYmlsZSBkb3BvIGlsIHJpcGllZ286ICQoJF8uRXhjZXB0aW9uLk1lc3NhZ2UpIiB9Cn0KaWYgKCRyaXBpZWdvKSB7IFNjcml2aSAicmlwaWVnbyBzdSBSdXN0RGVzazogJG1vdGl2b1JpcGllZ28iOyByZXR1cm4gfQojIGxhdm9ybyA4NDogc2NyaXB0IG51b3ZvIHBlciBpbCBwcm9zc2ltbyBnaXJvLiBTb2xvIGRhbGxlIHJlbGVhc2UgZ2lyby12TiBkZWwgbm9zdHJvIEdpdEh1YiAoaW5kaXJpenpvIHNjcml0dG8gcXVpKSwgc29sbyBjb24KIyBsJ2ltcHJvbnRhIGNoZSBkaWNlIGxhIGNvbnNvbGUsIG1haSB1bmEgdmVyc2lvbmUgcGl1JyB2ZWNjaGlhOyBzaSBzb3N0aXR1aXNjZSBkb3BvIGlsIGNvbnRyb2xsbywgbWFpIGRlbnRybyB1biBjb2xsZWdhbWVudG8KdHJ5IHsKICAkc3IgPSAiJCgkcmlzcC5zY3JpcHQucmVsZWFzZSkiOyAkc3MgPSAiJCgkcmlzcC5zY3JpcHQuc2hhMjU2KSIKICBpZiAoJHNyIC1jbWF0Y2ggJ15naXJvLXYoWzAtOV17MSw0fSlceicgLWFuZCBbaW50XSRtYXRjaGVzWzFdIC1ndCAkZ2lyb1ZlciAtYW5kICRzcyAtY21hdGNoICdeWzAtOWEtZkEtRl17NjR9XHonKSB7CiAgICAkbWUgPSBKb2luLVBhdGggJGRpciAiZ2lyby5wczEiCiAgICAkbnVvdm8gPSBKb2luLVBhdGggJGRpciAiZ2lyby5wczEubnVvdm8iCiAgICBpZiAoKENvbGxlZ2F0byAkZGlyKSAtb3IgKENvbGxlZ2F0byAkbWUpKSB7IHRocm93ICJjYXJ0ZWxsYSBvIHNjcmlwdCBjb2xsZWdhdGkgYWx0cm92ZSIgfQogICAgaWYgKC1ub3QgKFRlc3QtUGF0aCAtTGl0ZXJhbFBhdGggJGdqRmlsZSkpIHsgdGhyb3cgIm1hbmNhIGdpcm8uanNvbjogbG8gc2NyaXB0IG51b3ZvIG5vbiBzYXByZWJiZSBhIGNoZSBjb25zb2xlIHBhcmxhcmUiIH0KICAgIFJlbW92ZS1JdGVtIC1MaXRlcmFsUGF0aCAkbnVvdm8gLUZvcmNlIC1FcnJvckFjdGlvbiBTaWxlbnRseUNvbnRpbnVlCiAgICBJbnZva2UtV2ViUmVxdWVzdCAtVXJpICJodHRwczovL2dpdGh1Yi5jb20vU2ltb25lQ2FsYW1pdGEyMC9mYXN0bWVkaWEtY2xpZW50L3JlbGVhc2VzL2Rvd25sb2FkLyRzci9naXJvLnBzMSIgLU91dEZpbGUgJG51b3ZvIC1Vc2VCYXNpY1BhcnNpbmcgLVRpbWVvdXRTZWMgMTIwCiAgICBpZiAoKEdldC1GaWxlSGFzaCAtTGl0ZXJhbFBhdGggJG51b3ZvIC1BbGdvcml0aG0gU0hBMjU2KS5IYXNoIC1uZSAkc3MuVG9VcHBlcigpKSB7IFJlbW92ZS1JdGVtIC1MaXRlcmFsUGF0aCAkbnVvdm8gLUZvcmNlIC1FcnJvckFjdGlvbiBTaWxlbnRseUNvbnRpbnVlOyB0aHJvdyAiaW1wcm9udGEgZGl2ZXJzYSIgfQogICAgTW92ZS1JdGVtIC1MaXRlcmFsUGF0aCAkbnVvdm8gLURlc3RpbmF0aW9uICRtZSAtRm9yY2UKICAgIFNjcml2aSAic2NyaXB0IGRlbCBjb250cm9sbG8gYWdnaW9ybmF0byBhICRzciAodmFsZSBkYWwgcHJvc3NpbW8gZ2lybykiCiAgfQp9IGNhdGNoIHsgU2NyaXZpICJzY3JpcHQgZGVsIGNvbnRyb2xsbyBub24gYWdnaW9ybmF0bzogJCgkXy5FeGNlcHRpb24uTWVzc2FnZSkiIH0KJHYgPSAiJCgkcmlzcC52ZXJzaW9uZSkiCmlmICgkY29uTWFyY2hpbykgewogICMgbGF2b3JvIDgzOiBhZ2dpb3JuYW1lbnRvIGRpIEZhc3RtZWRpYUFzc2lzdGVuemEuIE1haSBsYSB2ZXJzaW9uZSBkaSBSdXN0RGVzayBxdWk6IGlsIFBDIHJlc3RhIEZhc3RtZWRpYUFzc2lzdGVuemEKICAkcmVsID0gIiQoJHJpc3AubWFyY2hpby5yZWxlYXNlKSIKICBpZiAoLW5vdCAkcmVsKSB7IFNjcml2aSAiZGF0aSBtYW5kYXRpIChGYXN0bWVkaWFBc3Npc3RlbnphICR2ZXJSRCAkcmVsRm0pIjsgcmV0dXJuIH0KICBmdW5jdGlvbiBFc2l0b0ZtKCRzdGF0bywgJGRldCkgewogICAgU2NyaXZpICJhZ2dpb3JuYW1lbnRvIGRpIEZhc3RtZWRpYUFzc2lzdGVuemEgYSAkKCRyZWwpOiAkc3RhdG8gJGRldCIKICAgIHRyeSB7IE1hbmRhIEB7IHNlZGUgPSAkc2VkZTsgZ2lybyA9ICRnaXJvVmVyOyBpZCA9ICRpZDsgc2VncmV0byA9ICRzZWc7IHNpc3RlbWEgPSAnd2luZG93cyc7IHZlcnNpb25lID0gKFZlcnNpb25lUkQpOyBwcm9ncmFtbWEgPSAnRmFzdG1lZGlhQXNzaXN0ZW56YSc7IHJlbGVhc2UgPSAoTGVnZ2lSZWxlYXNlKTsgZXNpdG8gPSBAeyBzdGF0byA9ICRzdGF0bzsgdmVyc2lvbmUgPSAkcmVsOyBkZXR0YWdsaW8gPSAiJGRldCIgfSB9IHwgT3V0LU51bGwgfSBjYXRjaCB7fQogIH0KICAkbnVvdmEgPSBWZXJzaW9uZVJlbCAkcmVsCiAgaWYgKC1ub3QgJG51b3ZhKSB7ICRyZWwgPSAiIjsgRXNpdG9GbSAnZXJyb3JlJyAncmVsZWFzZSBub24gdmFsaWRhJzsgcmV0dXJuIH0KICAkYmFzZSA9ICJ7MH0uezF9LnsyfSIgLWYgJG51b3ZhLk1ham9yLCAkbnVvdmEuTWlub3IsICRudW92YS5CdWlsZAogICRwcmltYSA9IFZlcnNpb25lUmVsICRyZWxGbQogICMgbWFpIGluZGlldHJvOiBjb24gbGEgcmVsZWFzZSBpbnN0YWxsYXRhIG5vdGEgc2kgY29uZnJvbnRhIHR1dHRvOyBzZSBub24gZScgbm90YSwgc29sbyBzZSBSdXN0RGVzayBkZW50cm8gZScgcGl1JyBudW92bwogIGlmICgkcHJpbWEpIHsgaWYgKCRudW92YSAtbGUgJHByaW1hKSB7IFNjcml2aSAicmVsZWFzZSAkcmVsIG5vbiBwaXUnIG51b3ZhIGRpICQoJHJlbEZtKTogbmllbnRlIjsgcmV0dXJuIH0gfQogIGVsc2VpZiAoLW5vdCAkdmVyUkQgLW9yIFt2ZXJzaW9uXSRiYXNlIC1sZSBbdmVyc2lvbl0kdmVyUkQpIHsgU2NyaXZpICJyZWxlYXNlICQoJHJlbCk6IHF1ZWxsYSBpbnN0YWxsYXRhIG5vbiBlJyBub3RhIGUgUnVzdERlc2sgZGVudHJvICgkdmVyUkQpIG5vbiBlJyBwaXUnIHZlY2NoaW86IG5pZW50ZSI7IHJldHVybiB9CiAgdHJ5IHsKICAkY29ubiA9IEAoR2V0LUNpbUluc3RhbmNlIFdpbjMyX1Byb2Nlc3MgLUZpbHRlciAiTmFtZT0nRmFzdG1lZGlhQXNzaXN0ZW56YS5leGUnIiAtRXJyb3JBY3Rpb24gU2lsZW50bHlDb250aW51ZSB8IFdoZXJlLU9iamVjdCB7ICIkKCRfLkNvbW1hbmRMaW5lKSIgLW1hdGNoICctLShjbXxjb25uZWN0fGZpbGUtdHJhbnNmZXJ8cG9ydC1mb3J3YXJkfHJkcHx2aWV3LWNhbWVyYXx0ZXJtaW5hbClcYicgfSkKICBpZiAoJGNvbm4uQ291bnQpIHsgRXNpdG9GbSAncmltYW5kYXRvJyAnY29sbGVnYW1lbnRvIGluIGNvcnNvJzsgcmV0dXJuIH0KICAkYXR0ZXNvID0gIiQoJHJpc3AubWFyY2hpby5zaGEyNTYpIgogIGlmICgkYXR0ZXNvIC1jbm90bWF0Y2ggJ15bMC05YS1mQS1GXXs2NH1ceicpIHsgRXNpdG9GbSAnZXJyb3JlJyAnaW1wcm9udGEgZGkgRmFzdG1lZGlhQXNzaXN0ZW56YS5leGUgbWFuY2FudGUnOyByZXR1cm4gfQogICRhZ2cgPSBKb2luLVBhdGggJGRpciAiYWdnaW9ybmFtZW50byIKICBOZXctSXRlbSAtSXRlbVR5cGUgRGlyZWN0b3J5IC1Gb3JjZSAtUGF0aCAkYWdnIHwgT3V0LU51bGwKICAkZW52OlRFTVAgPSAkYWdnOyAkZW52OlRNUCA9ICRhZ2cgICAjIGNvbWUgcGVyIFJ1c3REZXNrOiBDOlxXaW5kb3dzXFRlbXAgbGEgc2NyaXZvbm8gYW5jaGUgZ2xpIHV0ZW50aQogICRmID0gSm9pbi1QYXRoICRhZ2cgIkZhc3RtZWRpYUFzc2lzdGVuemEtJHJlbC5leGUiCiAgUmVtb3ZlLUl0ZW0gLUxpdGVyYWxQYXRoICRmIC1Gb3JjZSAtRXJyb3JBY3Rpb24gU2lsZW50bHlDb250aW51ZQogIHRyeSB7IEludm9rZS1XZWJSZXF1ZXN0IC1VcmkgImh0dHBzOi8vZ2l0aHViLmNvbS9TaW1vbmVDYWxhbWl0YTIwL2Zhc3RtZWRpYS1jbGllbnQvcmVsZWFzZXMvZG93bmxvYWQvJHJlbC9GYXN0bWVkaWFBc3Npc3RlbnphLmV4ZSIgLU91dEZpbGUgJGYgLVVzZUJhc2ljUGFyc2luZyAtVGltZW91dFNlYyA2MDAgfSBjYXRjaCB7IEVzaXRvRm0gJ2Vycm9yZScgJ2Rvd25sb2FkIG5vbiByaXVzY2l0byc7IHJldHVybiB9CiAgaWYgKChHZXQtRmlsZUhhc2ggLUxpdGVyYWxQYXRoICRmIC1BbGdvcml0aG0gU0hBMjU2KS5IYXNoIC1uZSAkYXR0ZXNvLlRvVXBwZXIoKSkgeyBSZW1vdmUtSXRlbSAtTGl0ZXJhbFBhdGggJGYgLUZvcmNlIC1FcnJvckFjdGlvbiBTaWxlbnRseUNvbnRpbnVlOyBFc2l0b0ZtICdlcnJvcmUnICdpbCBmaWxlIHNjYXJpY2F0byBub24gY29ycmlzcG9uZGUgYWxsIGltcHJvbnRhJzsgcmV0dXJuIH0KICAkb3JtYSA9IHsgdHJ5IHsgJGkgPSBHZXQtSXRlbSAtTGl0ZXJhbFBhdGggJGZtIC1FcnJvckFjdGlvbiBTdG9wOyAiJCgkaS5MYXN0V3JpdGVUaW1lVXRjLlRpY2tzKS8kKCRpLkxlbmd0aCkiIH0gY2F0Y2ggeyAiIiB9IH0KICAkb3JtYVByaW1hID0gJiAkb3JtYQogIFNjcml2aSAiaW5zdGFsbG8gRmFzdG1lZGlhQXNzaXN0ZW56YSAkcmVsIChpbXByb250YSBjb250cm9sbGF0YSkiCiAgIyBjb21lIGlsIGNvbWFuZG86ICItLXNpbGVudC1pbnN0YWxsIiB0aWVuZSBJRCwgY2hpYXZlLCBzZXJ2ZXIgZSBwYXNzd29yZCAoY29uZmlndXJhemlvbmUgZGVsIHNlcnZpemlvKTsgbmllbnRlIC1XYWl0LAogICMgc2kgYXNwZXR0YSBjaGUgbm9uIHJlc3RpIG5lc3N1biBwcm9jZXNzbyAiLS1zaWxlbnQtaW5zdGFsbCIgKGFsIG1hc3NpbW8gMTAgbWludXRpKQogICRwciA9IFN0YXJ0LVByb2Nlc3MgLUZpbGVQYXRoICRmIC1Bcmd1bWVudExpc3QgIi0tc2lsZW50LWluc3RhbGwiIC1QYXNzVGhydQogIGZvciAoJGkgPSAwOyAkaSAtbHQgMzAwOyAkaSsrKSB7CiAgICBTdGFydC1TbGVlcCAtU2Vjb25kcyAyCiAgICBpZiAoLW5vdCAkcHIuSGFzRXhpdGVkKSB7IGNvbnRpbnVlIH0KICAgIGlmICgtbm90IEAoR2V0LUNpbUluc3RhbmNlIFdpbjMyX1Byb2Nlc3MgLUZpbHRlciAiTmFtZSBMSUtFICdGYXN0bWVkaWFBc3Npc3RlbnphJSciIC1FcnJvckFjdGlvbiBTaWxlbnRseUNvbnRpbnVlIHwgV2hlcmUtT2JqZWN0IHsgIiQoJF8uQ29tbWFuZExpbmUpIiAtbWF0Y2ggJy0tc2lsZW50LWluc3RhbGwnIH0pLkNvdW50KSB7IGJyZWFrIH0KICB9CiAgZm9yICgkaSA9IDA7ICRpIC1sdCAzMCAtYW5kIC1ub3QgKChWZXJzaW9uZVJEKSAtZXEgJGJhc2UgLWFuZCAoR2V0LVNlcnZpY2UgLU5hbWUgRmFzdG1lZGlhQXNzaXN0ZW56YSAtRXJyb3JBY3Rpb24gU2lsZW50bHlDb250aW51ZSkpOyAkaSsrKSB7IFN0YXJ0LVNsZWVwIC1TZWNvbmRzIDIgfQogIFN0YXJ0LVNsZWVwIC1TZWNvbmRzIDUKICB0cnkgeyBTdGFydC1TZXJ2aWNlIC1OYW1lIEZhc3RtZWRpYUFzc2lzdGVuemEgLUVycm9yQWN0aW9uIFNpbGVudGx5Q29udGludWUgfSBjYXRjaCB7fQogIFJlbW92ZS1JdGVtIC1MaXRlcmFsUGF0aCAkZiAtRm9yY2UgLUVycm9yQWN0aW9uIFNpbGVudGx5Q29udGludWUKICAkaWQyID0gIiIKICBmb3IgKCRpID0gMDsgJGkgLWx0IDEwIC1hbmQgLW5vdCAkaWQyOyAkaSsrKSB7ICRpZDIgPSAoTGFuY2lhICRmbSAnLS1nZXQtaWQnKSAtcmVwbGFjZSAnW14wLTldJywgJyc7IGlmICgtbm90ICRpZDIpIHsgU3RhcnQtU2xlZXAgLVNlY29uZHMgMyB9IH0KICAkb3JtYURvcG8gPSAmICRvcm1hCiAgaWYgKChWZXJzaW9uZVJEKSAtZXEgJGJhc2UgLWFuZCAkb3JtYURvcG8gLWFuZCAkb3JtYURvcG8gLW5lICRvcm1hUHJpbWEpIHsKICAgICMgaW5zdGFsbGF0bzogaWwgc2Vnbm8gc2kgcmlzY3JpdmUgZGEgemVybyAobWFpIGRlbnRybyB1biBmaWxlIGNvbGxlZ2F0byksIHNvbG8gaW4gdW5hIGNhcnRlbGxhIGRpIFNZU1RFTSBvIEFkbWluaXN0cmF0b3JzCiAgICAkY2FydCA9IFNwbGl0LVBhdGggLVBhcmVudCAkc2Vnbm9SZWwKICAgIGlmIChGaWRhdGEgJGNhcnQpIHsKICAgICAgdHJ5IHsgW0lPLkZpbGVdOjpEZWxldGUoJHNlZ25vUmVsKTsgW0lPLkZpbGVdOjpXcml0ZUFsbFRleHQoJHNlZ25vUmVsLCAkcmVsKSB9IGNhdGNoIHsgU2NyaXZpICJzZWdubyBkZWxsYSByZWxlYXNlIG5vbiBzY3JpdHRvOiAkKCRfLkV4Y2VwdGlvbi5NZXNzYWdlKSIgfQogICAgfSBlbHNlIHsgU2NyaXZpICJzZWdubyBkZWxsYSByZWxlYXNlIG5vbiBzY3JpdHRvOiBjYXJ0ZWxsYSAkY2FydCBtYW5jYW50ZSBvIG5vbiBkaSB1biBhbW1pbmlzdHJhdG9yZSIgfQogICAgaWYgKCRpZDIgLWFuZCAkaWQgLWFuZCAkaWQyIC1uZSAkaWQpIHsgRXNpdG9GbSAnZXJyb3JlJyAiYWdnaW9ybmF0byBtYSBsJ0lEIGUnIGNhbWJpYXRvICgkaWQgLT4gJGlkMikiIH0KICAgIGVsc2VpZiAoLW5vdCAkaWQyKSB7IEVzaXRvRm0gJ2Vycm9yZScgImFnZ2lvcm5hdG8gbWEgbCdJRCBub24gc2kgbGVnZ2UiIH0KICAgIGVsc2UgeyBFc2l0b0ZtICdvaycgImRhICQoaWYgKCRyZWxGbSkgeyAkcmVsRm0gfSBlbHNlIHsgJHZlclJEIH0pIiB9CiAgfSBlbHNlIHsgRXNpdG9GbSAnZXJyb3JlJyAiaW5zdGFsbGF6aW9uZSBub24gcml1c2NpdGEgKHZlcnNpb25lICQoVmVyc2lvbmVSRCksIGZpbGUgJChpZiAoJG9ybWFEb3BvIC1uZSAkb3JtYVByaW1hKSB7ICdjYW1iaWF0bycgfSBlbHNlIHsgJ25vbiBjYW1iaWF0bycgfSkpIiB9CiAgfSBjYXRjaCB7IEVzaXRvRm0gJ2Vycm9yZScgImVycm9yZSBpbXByZXZpc3RvOiAkKCRfLkV4Y2VwdGlvbi5NZXNzYWdlKSIgfQogICMgbGF2b3JvIDkwIChEZWNpc2lvbmUgOTkpOiBkb3BvIGwnYWdnaW9ybmFtZW50byBGYXN0bWVkaWFBc3Npc3RlbnphIGRldmUgZXNzZXJjaSBlIGdpcmFyZTsgc2Ugbm8gKGFudGl2aXJ1cykgUnVzdERlc2sgdWZmaWNpYWxlCiAgaWYgKC1ub3QgKChUZXN0LVBhdGggLUxpdGVyYWxQYXRoICRmbSkgLWFuZCAoR2lyYSAnRmFzdG1lZGlhQXNzaXN0ZW56YScpKSkgewogICAgJG0gPSBSaXBpZWdvICJkb3BvIGwnYWdnaW9ybmFtZW50byBhICRyZWwgRmFzdG1lZGlhQXNzaXN0ZW56YSAkKGlmIChUZXN0LVBhdGggLUxpdGVyYWxQYXRoICRmbSkgeyAnbm9uIHBhcnRlJyB9IGVsc2UgeyAnbm9uIGMnJ2UnJyBwaXUnIH0pIiAkcmlzcC51ZmZpY2lhbGUKICAgICR2ciA9ICIiOyB0cnkgeyAkdnIgPSAiJCgoR2V0LUl0ZW0gLUxpdGVyYWxQYXRoICRyZEV4ZSkuVmVyc2lvbkluZm8uUHJvZHVjdFZlcnNpb24pIiAtcmVwbGFjZSAnW14wLTkuXS4qJCcsICcnIH0gY2F0Y2gge30KICAgIHRyeSB7IE1hbmRhIEB7IHNlZGUgPSAkc2VkZTsgZ2lybyA9ICRnaXJvVmVyOyBpZCA9ICRpZDsgc2VncmV0byA9ICRzZWc7IHNpc3RlbWEgPSAnd2luZG93cyc7IHZlcnNpb25lID0gJHZyOyBwcm9ncmFtbWEgPSAnUnVzdERlc2snOyByaXBpZWdvID0gQHsgbW90aXZvID0gJG07IHBhc3N3b3JkID0gJHB3TnVvdmEgfSB9IHwgT3V0LU51bGwgfSBjYXRjaCB7IFNjcml2aSAiY29uc29sZSBub24gcmFnZ2l1bmdpYmlsZSBkb3BvIGlsIHJpcGllZ286ICQoJF8uRXhjZXB0aW9uLk1lc3NhZ2UpIiB9CiAgfQogIHJldHVybgp9CmlmICgtbm90ICR2KSB7IFNjcml2aSAiZGF0aSBtYW5kYXRpIChSdXN0RGVzayAkdmVyUkQpIjsgcmV0dXJuIH0KZnVuY3Rpb24gRXNpdG8oJHN0YXRvLCAkZGV0KSB7CiAgU2NyaXZpICJhZ2dpb3JuYW1lbnRvIGEgJCgkdik6ICRzdGF0byAkZGV0IgogIHRyeSB7IE1hbmRhIEB7IHNlZGUgPSAkc2VkZTsgZ2lybyA9ICRnaXJvVmVyOyBpZCA9ICRpZDsgc2VncmV0byA9ICRzZWc7IHNpc3RlbWEgPSAnd2luZG93cyc7IHZlcnNpb25lID0gKFZlcnNpb25lUkQpOyBlc2l0byA9IEB7IHN0YXRvID0gJHN0YXRvOyB2ZXJzaW9uZSA9ICR2OyBkZXR0YWdsaW8gPSAiJGRldCIgfSB9IHwgT3V0LU51bGwgfSBjYXRjaCB7fQp9CiMgc29sbyBjaWZyZSBBU0NJSSBlIG5pZW50ZSBhIGNhcG8gaW4gZm9uZG8gKGluIC5ORVQgXGQgYWNjZXR0YSBhbmNoZSBhbHRyZSBjaWZyZSBlICQgYWNjZXR0YSB1biBhIGNhcG8gZmluYWxlKQppZiAoJHYgLWNub3RtYXRjaCAnXlswLTldezEsM31cLlswLTldezEsM31cLlswLTldezEsM31ceicpIHsgJHYgPSAiIjsgRXNpdG8gJ2Vycm9yZScgJ3ZlcnNpb25lIG5vbiB2YWxpZGEnOyByZXR1cm4gfQppZiAoLW5vdCAkdmVyUkQpIHsgRXNpdG8gJ2Vycm9yZScgJ3ZlcnNpb25lIGluc3RhbGxhdGEgbm9uIGxldHRhJzsgcmV0dXJuIH0KaWYgKFt2ZXJzaW9uXSR2IC1sZSBbdmVyc2lvbl0kdmVyUkQpIHsgU2NyaXZpICJ2ZXJzaW9uZSAkdiBub24gcGl1JyBudW92YSBkaSAkKCR2ZXJSRCk6IG5pZW50ZSI7IHJldHVybiB9CnRyeSB7CiRjb25uID0gQChHZXQtQ2ltSW5zdGFuY2UgV2luMzJfUHJvY2VzcyAtRmlsdGVyICJOYW1lPSdydXN0ZGVzay5leGUnIiAtRXJyb3JBY3Rpb24gU2lsZW50bHlDb250aW51ZSB8IFdoZXJlLU9iamVjdCB7ICIkKCRfLkNvbW1hbmRMaW5lKSIgLW1hdGNoICctLShjbXxjb25uZWN0fGZpbGUtdHJhbnNmZXJ8cG9ydC1mb3J3YXJkfHJkcHx2aWV3LWNhbWVyYXx0ZXJtaW5hbClcYicgfSkKaWYgKCRjb25uLkNvdW50KSB7IEVzaXRvICdyaW1hbmRhdG8nICdjb2xsZWdhbWVudG8gaW4gY29yc28nOyByZXR1cm4gfQokbm9tZSA9ICQoaWYgKCRtc2kpIHsgInJ1c3RkZXNrLSR2LXg4Nl82NC5tc2kiIH0gZWxzZSB7ICJydXN0ZGVzay0kdi14ODZfNjQuZXhlIiB9KQokYXR0ZXNvID0gIiQoJHJpc3AuaW1wcm9udGUuJG5vbWUpIgppZiAoJGF0dGVzbyAtbm90bWF0Y2ggJ15bMC05YS1mQS1GXXs2NH0kJykgeyBFc2l0byAnZXJyb3JlJyAiaW1wcm9udGEgZGkgJG5vbWUgbWFuY2FudGUiOyByZXR1cm4gfQokYWdnID0gSm9pbi1QYXRoICRkaXIgImFnZ2lvcm5hbWVudG8iCk5ldy1JdGVtIC1JdGVtVHlwZSBEaXJlY3RvcnkgLUZvcmNlIC1QYXRoICRhZ2cgfCBPdXQtTnVsbAokZW52OlRFTVAgPSAkYWdnOyAkZW52OlRNUCA9ICRhZ2cgICAjIGxhdm9ybyA2OCwgcHJlY2F1emlvbmU6IEM6XFdpbmRvd3NcVGVtcCBsYSBzY3Jpdm9ubyBhbmNoZSBnbGkgdXRlbnRpCiRmID0gSm9pbi1QYXRoICRhZ2cgJG5vbWUKUmVtb3ZlLUl0ZW0gLUxpdGVyYWxQYXRoICRmIC1Gb3JjZSAtRXJyb3JBY3Rpb24gU2lsZW50bHlDb250aW51ZQp0cnkgeyBJbnZva2UtV2ViUmVxdWVzdCAtVXJpICJodHRwczovL2dpdGh1Yi5jb20vcnVzdGRlc2svcnVzdGRlc2svcmVsZWFzZXMvZG93bmxvYWQvJHYvJG5vbWUiIC1PdXRGaWxlICRmIC1Vc2VCYXNpY1BhcnNpbmcgLVRpbWVvdXRTZWMgNjAwIH0gY2F0Y2ggeyBFc2l0byAnZXJyb3JlJyAnZG93bmxvYWQgbm9uIHJpdXNjaXRvJzsgcmV0dXJuIH0KaWYgKChHZXQtRmlsZUhhc2ggLUxpdGVyYWxQYXRoICRmIC1BbGdvcml0aG0gU0hBMjU2KS5IYXNoIC1uZSAkYXR0ZXNvLlRvVXBwZXIoKSkgeyBSZW1vdmUtSXRlbSAtTGl0ZXJhbFBhdGggJGYgLUZvcmNlIC1FcnJvckFjdGlvbiBTaWxlbnRseUNvbnRpbnVlOyBFc2l0byAnZXJyb3JlJyAnaWwgZmlsZSBzY2FyaWNhdG8gbm9uIGNvcnJpc3BvbmRlIGFsbCBpbXByb250YSc7IHJldHVybiB9CiRmaXJtYSA9IEdldC1BdXRoZW50aWNvZGVTaWduYXR1cmUgLUxpdGVyYWxQYXRoICRmCmlmICgkZmlybWEuU3RhdHVzIC1uZSAnVmFsaWQnKSB7IFJlbW92ZS1JdGVtIC1MaXRlcmFsUGF0aCAkZiAtRm9yY2UgLUVycm9yQWN0aW9uIFNpbGVudGx5Q29udGludWU7IEVzaXRvICdlcnJvcmUnICJmaXJtYSBkaSBXaW5kb3dzIG5vbiB2YWxpZGEgKCQoJGZpcm1hLlN0YXR1cykpIjsgcmV0dXJuIH0KU2NyaXZpICJpbnN0YWxsbyAkbm9tZSAoZmlybWF0byBkYSAkKCRmaXJtYS5TaWduZXJDZXJ0aWZpY2F0ZS5TdWJqZWN0KSkiCiRjb2RpY2UgPSAiIgp0cnkgewogIGlmICgkbXNpKSB7ICRwciA9IFN0YXJ0LVByb2Nlc3MgLUZpbGVQYXRoIG1zaWV4ZWMuZXhlIC1Bcmd1bWVudExpc3QgIi9pIGAiJGZgIiAvcW4gL25vcmVzdGFydCIgLVdhaXQgLVBhc3NUaHJ1OyAkY29kaWNlID0gJHByLkV4aXRDb2RlIH0KICBlbHNlIHsgICAjIG5pZW50ZSAtV2FpdDogYXNwZXR0ZXJlYmJlIGFuY2hlIGlsIFJ1c3REZXNrICItLXRyYXkiIGNoZSBsJ2FnZ2lvcm5hbWVudG8gcmlhcHJlIChyZXN0ZXJlYmJlIGZlcm1vIHBlciBzZW1wcmUpCiAgICAjIGlsIGZpbGUgc2NhcmljYXRvIGFwcmUgdW4gc2Vjb25kbyBydXN0ZGVzay5leGUgY29uICItLXVwZGF0ZSIgZWQgZXNjZSBzdWJpdG86IHNpIGFzcGV0dGEgY2hlIG5vbiBuZSByZXN0aSBuZXNzdW5vCiAgICAkcHIgPSBTdGFydC1Qcm9jZXNzIC1GaWxlUGF0aCAkZiAtQXJndW1lbnRMaXN0ICItLXVwZGF0ZSIgLVBhc3NUaHJ1CiAgICBpZiAoJHByLldhaXRGb3JFeGl0KDYwMDAwMCkpIHsgJGNvZGljZSA9ICRwci5FeGl0Q29kZSB9IGVsc2UgeyAkY29kaWNlID0gJ25vbiBmaW5pdG8gaW4gMTAgbWludXRpJyB9CiAgICBmb3IgKCRpID0gMDsgJGkgLWx0IDE1MDsgJGkrKykgewogICAgICBpZiAoLW5vdCBAKEdldC1DaW1JbnN0YW5jZSBXaW4zMl9Qcm9jZXNzIC1GaWx0ZXIgIk5hbWUgTElLRSAncnVzdGRlc2slJyIgLUVycm9yQWN0aW9uIFNpbGVudGx5Q29udGludWUgfCBXaGVyZS1PYmplY3QgeyAiJCgkXy5Db21tYW5kTGluZSkiIC1tYXRjaCAnXHMtLXVwZGF0ZVxiJyB9KS5Db3VudCkgeyBicmVhayB9CiAgICAgIFN0YXJ0LVNsZWVwIC1TZWNvbmRzIDIKICAgIH0KICB9Cn0gY2F0Y2ggeyAkY29kaWNlID0gJF8uRXhjZXB0aW9uLk1lc3NhZ2UgfQpmb3IgKCRpID0gMDsgJGkgLWx0IDkwIC1hbmQgKFZlcnNpb25lUkQpIC1uZSAkdjsgJGkrKykgeyBTdGFydC1TbGVlcCAtU2Vjb25kcyAyIH0KU3RhcnQtU2xlZXAgLVNlY29uZHMgNQp0cnkgeyBTdGFydC1TZXJ2aWNlIC1OYW1lIFJ1c3REZXNrIC1FcnJvckFjdGlvbiBTaWxlbnRseUNvbnRpbnVlIH0gY2F0Y2gge30KUmVtb3ZlLUl0ZW0gLUxpdGVyYWxQYXRoICRmIC1Gb3JjZSAtRXJyb3JBY3Rpb24gU2lsZW50bHlDb250aW51ZQokaWQyID0gIiIKZm9yICgkaSA9IDA7ICRpIC1sdCAxMCAtYW5kIC1ub3QgJGlkMjsgJGkrKykgeyAkaWQyID0gKExhbmNpYSAkZXhlICctLWdldC1pZCcpIC1yZXBsYWNlICdbXjAtOV0nLCAnJzsgaWYgKC1ub3QgJGlkMikgeyBTdGFydC1TbGVlcCAtU2Vjb25kcyAzIH0gfQppZiAoKFZlcnNpb25lUkQpIC1lcSAkdikgewogIGlmICgkaWQyIC1hbmQgJGlkIC1hbmQgJGlkMiAtbmUgJGlkKSB7IEVzaXRvICdlcnJvcmUnICJhZ2dpb3JuYXRvIG1hIGwnSUQgZScgY2FtYmlhdG8gKCRpZCAtPiAkaWQyKSIgfSBlbHNlIHsgRXNpdG8gJ29rJyAiZGEgJHZlclJEIiB9Cn0gZWxzZSB7IEVzaXRvICdlcnJvcmUnICJpbnN0YWxsYXppb25lIG5vbiByaXVzY2l0YSAoY29kaWNlICRjb2RpY2UpIiB9Cn0gY2F0Y2ggeyBFc2l0byAnZXJyb3JlJyAiZXJyb3JlIGltcHJldmlzdG86ICQoJF8uRXhjZXB0aW9uLk1lc3NhZ2UpIiB9Cg==')), (New-Object Text.UTF8Encoding $true))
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
