# GENERATO dalla console (master/app/giro_pc.py, GIRO_PS, ramo lavoro-84-msi-3-0-8 di fastmedia-assistenza-remota) con
# __MASTER__ = http://127.0.0.1:8800 (console finta delle prove) e __SEDE_ID__ = 1. Non modificare a mano: rigenerare.
# Fastmedia Assistenza Remota - controllo giornaliero del PC (lavoro 09). Gira come SYSTEM (Utilita' di pianificazione).
# Manda alla console i dati del PC. Se un amministratore ha deciso una versione nuova di RustDesk, la installa:
# solo dal sito ufficiale di RustDesk (indirizzo scritto qui), solo con l'impronta giusta e la firma di Windows valida,
# mai una versione piu' vecchia, mai durante un collegamento. Dalla console arrivano solo il numero e le impronte.
# Lavoro 83: sui PC con FastmediaAssistenza aggiorna quello, con le stesse regole: solo dalle release di
# fastmedia-client (indirizzo scritto qui), solo con l'impronta giusta (il programma non e' firmato), stesso ID e server.
$ErrorActionPreference = "Stop"
$ProgressPreference = "SilentlyContinue"
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
# lavoro 84 (Decisione 96): versione di questo script. Lo script e' lo stesso su tutti i PC; console e numero del server
# stanno in giro.json accanto (cartella di SYSTEM). Si aggiorna da solo, solo dalle release del nostro GitHub (sotto).
$giroVer = 1
$master = 'http://127.0.0.1:8800'; $sede = '1'
$dir = "$env:windir\System32\config\systemprofile\AppData\Local\Fastmedia"
$log = Join-Path $dir "giro.log"
function Scrivi($t) { try { Add-Content -LiteralPath $log -Value ("{0} {1}" -f (Get-Date -Format 'yyyy-MM-dd HH:mm:ss'), $t) } catch {} }
try { if ((Get-Item -LiteralPath $log -ErrorAction Stop).Length -gt 200KB) { Remove-Item -LiteralPath $log -Force } } catch {}
function Collegato($p) { try { $i = Get-Item -LiteralPath $p -Force -ErrorAction Stop; return [bool]($i.Attributes -band [IO.FileAttributes]::ReparsePoint) } catch { return $false } }
$gjFile = Join-Path $dir "giro.json"
if ($master.StartsWith('__') -or $sede.StartsWith('__')) {
  # script uguale per tutti: i dati del PC da giro.json (mai da un collegamento)
  try {
    if (Collegato $gjFile) { throw "giro.json e' un collegamento" }
    $gj = Get-Content -LiteralPath $gjFile -Raw -ErrorAction Stop | ConvertFrom-Json
    if ("$($gj.master)" -cmatch '^https?://[A-Za-z0-9.-]+(:[0-9]{1,5})?$') { $master = "$($gj.master)" }   # http: demo e prove
    if ("$($gj.sede)" -cmatch '^[0-9]{1,9}$') { $sede = "$($gj.sede)" }
  } catch {}
  if ($master.StartsWith('__') -or $sede.StartsWith('__')) { Scrivi "manca giro.json: niente da fare (rilanciare il comando dell'accesso diretto)"; return }
} else {
  # script col nome della console dentro (comando o MSI): scrive giro.json per quando si aggiornera' a quello uguale per tutti.
  # Sempre, non solo se manca: un PC passato a un altro server col comando deve avere i dati del server di adesso
  try { if (-not (Collegato $dir) -and -not (Collegato $gjFile)) { [IO.File]::WriteAllText($gjFile, (@{ master = $master; sede = $sede } | ConvertTo-Json -Compress)) } } catch {}
}
$segFile = Join-Path $dir "pc-segreto.txt"
$exe = Join-Path $env:ProgramFiles "RustDesk\rustdesk.exe"
# lavoro 59: col programma col marchio si leggono i dati da FastmediaAssistenza (lavoro 83: e si aggiorna quello)
$fm = Join-Path $env:ProgramFiles "FastmediaAssistenza\FastmediaAssistenza.exe"
$conMarchio = Test-Path -LiteralPath $fm
if ($conMarchio -and (Test-Path -LiteralPath $exe)) {
  # come il comando: se c'e' anche RustDesk con un altro ID, il programma registrato in console e' RustDesk
  $idRd = ""; $idFm = ""
  try { $idRd = ((& $exe --get-id | Out-String).Trim()) -replace '[^0-9]', '' } catch {}
  try { $idFm = ((& $fm --get-id | Out-String).Trim()) -replace '[^0-9]', '' } catch {}
  if ($idRd -and $idFm -ne $idRd) { $conMarchio = $false }
}
if ($conMarchio) { $exe = $fm }
# lavoro 83: release di FastmediaAssistenza installata, dal segno che lasciano comando e MSI (un collegamento non si legge)
$segnoRel = Join-Path $env:ProgramData "Fastmedia\programma-release.txt"
function Collegamento($p) { try { $i = Get-Item -LiteralPath $p -Force -ErrorAction Stop; return [bool]($i.Attributes -band [IO.FileAttributes]::ReparsePoint) } catch { return $false } }
# cartella di SYSTEM o degli amministratori (come Fm-Fidato del comando), non un collegamento
function Fidata($p) { if (-not (Test-Path -LiteralPath $p) -or (Collegamento $p)) { return $false }; try { $o = (Get-Acl -LiteralPath $p -ErrorAction Stop).GetOwner([Security.Principal.SecurityIdentifier]).Value } catch { return $false }; return (@('S-1-5-18', 'S-1-5-32-544') -contains $o) }
function LeggiRelease {
  try {
    if ((Collegamento $segnoRel) -or -not (Fidata (Split-Path -Parent $segnoRel)) -or -not (Test-Path -LiteralPath $segnoRel)) { return "" }
    $r = (Get-Content -LiteralPath $segnoRel -Raw -ErrorAction Stop).Trim()
    if ($r -cmatch '^v[0-9]{1,3}\.[0-9]{1,3}\.[0-9]{1,3}-fm[0-9]{1,4}\z') { return $r }
  } catch {}
  return ""
}
function VersioneRel($r) { if ("$r" -cmatch '^v([0-9]{1,3})\.([0-9]{1,3})\.([0-9]{1,3})-fm([0-9]{1,4})\z') { return [version]("{0}.{1}.{2}.{3}" -f $matches[1], $matches[2], $matches[3], $matches[4]) }; return $null }
$relFm = $(if ($conMarchio) { LeggiRelease } else { "" })
if (-not (Test-Path -LiteralPath $segFile) -or -not (Test-Path -LiteralPath $exe)) { Scrivi "manca RustDesk o il segreto del PC: niente da fare"; return }
$seg = ((Get-Content -LiteralPath $segFile -Raw) -replace '[^A-Za-z0-9_-]', '')
$id = ""
try { $id = ((& $exe --get-id | Out-String).Trim()) -replace '[^0-9]', '' } catch {}
if (-not $id) { try { $id = ((Get-Content -LiteralPath (Join-Path $dir "pc-id.txt") -Raw) -replace '[^0-9]', '') } catch {} }
function VersioneRD { try { $v = (Get-Item -LiteralPath $exe).VersionInfo.ProductVersion; if ("$v" -cmatch '^[0-9]{1,3}\.[0-9]{1,3}\.[0-9]{1,3}') { return $matches[0] } } catch {}; return "" }
$verRD = VersioneRD
$msi = $false
try { $k = Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\RustDesk' -ErrorAction Stop; $msi = ($k.WindowsInstaller -eq 1) } catch {}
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

# in piu' rispetto al comando: stato dell'antivirus, aggiornamenti mancanti, BitLocker, amministratori, programmi
try {
  $st = @(Get-CimInstance -Namespace root/SecurityCenter2 -ClassName AntiVirusProduct -ErrorAction Stop | ForEach-Object {
    $h = '{0:x6}' -f [int]$_.productState
    $on = @('10', '11') -contains $h.Substring(2, 2); $agg = $h.Substring(4, 2) -eq '00'
    "$($_.displayName): " + $(if (-not $on) { 'spento' } elseif (-not $agg) { 'non aggiornato' } else { 'attivo e aggiornato' }) })
  if ($st.Count) {
    if ($st -match 'attivo e aggiornato') { $info.antivirus_stato = "attivo e aggiornato (" + ($st -join '; ') + ")" }
    elseif ($st -match 'non aggiornato') { $info.antivirus_stato = "non aggiornato (" + ($st -join '; ') + ")" }
    else { $info.antivirus_stato = "spento (" + ($st -join '; ') + ")" }
  }
} catch {}
try {
  $ricerca = (New-Object -ComObject Microsoft.Update.Session).CreateUpdateSearcher().Search("IsInstalled=0 and IsHidden=0 and Type='Software'")
  $n = $ricerca.Updates.Count; $tit = @()
  for ($i = 0; $i -lt [math]::Min($n, 5); $i++) { $tit += $ricerca.Updates.Item($i).Title }
  $info.aggiornamenti_mancanti = $(if ($n) { "$($n): " + ($tit -join '; ') } else { "nessuno" })
} catch {}
try {
  $bl = @(Get-CimInstance -Namespace root/cimv2/Security/MicrosoftVolumeEncryption -ClassName Win32_EncryptableVolume -ErrorAction Stop | Where-Object { $_.DriveLetter } | ForEach-Object { "$($_.DriveLetter) " + $(if ($_.ProtectionStatus -eq 1) { 'cifrato' } else { 'non cifrato' }) })
  if ($bl.Count) { $info.bitlocker = ($bl -join '; ') }
} catch {}
try { $info.admin_locali = (@(Get-LocalGroupMember -SID 'S-1-5-32-544' -ErrorAction Stop | ForEach-Object { $_.Name }) -join ', ') } catch {
  try {
    $g = (New-Object Security.Principal.SecurityIdentifier 'S-1-5-32-544').Translate([Security.Principal.NTAccount]).Value.Split('\')[-1]
    $info.admin_locali = (@(([ADSI]"WinNT://./$g,group").psbase.Invoke('Members') | ForEach-Object { $_.GetType().InvokeMember('Name', 'GetProperty', $null, $_, $null) }) -join ', ')
  } catch {}
}
$prog = @()
foreach ($chiave in @('HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\*', 'HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\*')) {
  $prog += @(Get-ItemProperty $chiave -ErrorAction SilentlyContinue | Where-Object { $_.DisplayName -and -not $_.SystemComponent -and -not $_.ParentKeyName } | ForEach-Object { ("$($_.DisplayName) $($_.DisplayVersion)").Trim() })
}
$prog = @($prog | Sort-Object -Unique | Select-Object -First 500)
function Manda($corpo) {
  $j = $corpo | ConvertTo-Json -Depth 4 -Compress
  return Invoke-RestMethod -Method Post -Uri "$master/api/pc/giro" -ContentType "application/json; charset=utf-8" -Body ([Text.Encoding]::UTF8.GetBytes($j)) -TimeoutSec 120
}
try {
  $risp = Manda @{ sede = $sede; giro = $giroVer; id = $id; segreto = $seg; sistema = 'windows'; versione = $verRD; formato = $(if ($msi) { 'msi' } else { 'exe' }); programma = $(if ($conMarchio) { 'FastmediaAssistenza' } else { 'RustDesk' }); release = $relFm; info = $info; programmi = $prog }
} catch { Scrivi "console non raggiungibile o richiesta rifiutata: $($_.Exception.Message) $($_.ErrorDetails.Message)"; return }
# lavoro 84: script nuovo per il prossimo giro. Solo dalle release giro-vN del nostro GitHub (indirizzo scritto qui), solo con
# l'impronta che dice la console, mai una versione piu' vecchia; si sostituisce dopo il controllo, mai dentro un collegamento
try {
  $sr = "$($risp.script.release)"; $ss = "$($risp.script.sha256)"
  if ($sr -cmatch '^giro-v([0-9]{1,4})\z' -and [int]$matches[1] -gt $giroVer -and $ss -cmatch '^[0-9a-fA-F]{64}\z') {
    $me = Join-Path $dir "giro.ps1"
    $nuovo = Join-Path $dir "giro.ps1.nuovo"
    if ((Collegato $dir) -or (Collegato $me)) { throw "cartella o script collegati altrove" }
    if (-not (Test-Path -LiteralPath $gjFile)) { throw "manca giro.json: lo script nuovo non saprebbe a che console parlare" }
    Remove-Item -LiteralPath $nuovo -Force -ErrorAction SilentlyContinue
    Invoke-WebRequest -Uri "https://github.com/SimoneCalamita20/fastmedia-client/releases/download/$sr/giro.ps1" -OutFile $nuovo -UseBasicParsing -TimeoutSec 120
    if ((Get-FileHash -LiteralPath $nuovo -Algorithm SHA256).Hash -ne $ss.ToUpper()) { Remove-Item -LiteralPath $nuovo -Force -ErrorAction SilentlyContinue; throw "impronta diversa" }
    Move-Item -LiteralPath $nuovo -Destination $me -Force
    Scrivi "script del controllo aggiornato a $sr (vale dal prossimo giro)"
  }
} catch { Scrivi "script del controllo non aggiornato: $($_.Exception.Message)" }
$v = "$($risp.versione)"
if ($conMarchio) {
  # lavoro 83: aggiornamento di FastmediaAssistenza. Mai la versione di RustDesk qui: il PC resta FastmediaAssistenza
  $rel = "$($risp.marchio.release)"
  if (-not $rel) { Scrivi "dati mandati (FastmediaAssistenza $verRD $relFm)"; return }
  function EsitoFm($stato, $det) {
    Scrivi "aggiornamento di FastmediaAssistenza a $($rel): $stato $det"
    try { Manda @{ sede = $sede; giro = $giroVer; id = $id; segreto = $seg; sistema = 'windows'; versione = (VersioneRD); programma = 'FastmediaAssistenza'; release = (LeggiRelease); esito = @{ stato = $stato; versione = $rel; dettaglio = "$det" } } | Out-Null } catch {}
  }
  $nuova = VersioneRel $rel
  if (-not $nuova) { $rel = ""; EsitoFm 'errore' 'release non valida'; return }
  $base = "{0}.{1}.{2}" -f $nuova.Major, $nuova.Minor, $nuova.Build
  $prima = VersioneRel $relFm
  # mai indietro: con la release installata nota si confronta tutto; se non e' nota, solo se RustDesk dentro e' piu' nuovo
  if ($prima) { if ($nuova -le $prima) { Scrivi "release $rel non piu' nuova di $($relFm): niente"; return } }
  elseif (-not $verRD -or [version]$base -le [version]$verRD) { Scrivi "release $($rel): quella installata non e' nota e RustDesk dentro ($verRD) non e' piu' vecchio: niente"; return }
  try {
  $conn = @(Get-CimInstance Win32_Process -Filter "Name='FastmediaAssistenza.exe'" -ErrorAction SilentlyContinue | Where-Object { "$($_.CommandLine)" -match '--(cm|connect|file-transfer|port-forward|rdp|view-camera|terminal)\b' })
  if ($conn.Count) { EsitoFm 'rimandato' 'collegamento in corso'; return }
  $atteso = "$($risp.marchio.sha256)"
  if ($atteso -cnotmatch '^[0-9a-fA-F]{64}\z') { EsitoFm 'errore' 'impronta di FastmediaAssistenza.exe mancante'; return }
  $agg = Join-Path $dir "aggiornamento"
  New-Item -ItemType Directory -Force -Path $agg | Out-Null
  $env:TEMP = $agg; $env:TMP = $agg   # come per RustDesk: C:\Windows\Temp la scrivono anche gli utenti
  $f = Join-Path $agg "FastmediaAssistenza-$rel.exe"
  Remove-Item -LiteralPath $f -Force -ErrorAction SilentlyContinue
  try { Invoke-WebRequest -Uri "https://github.com/SimoneCalamita20/fastmedia-client/releases/download/$rel/FastmediaAssistenza.exe" -OutFile $f -UseBasicParsing -TimeoutSec 600 } catch { EsitoFm 'errore' 'download non riuscito'; return }
  if ((Get-FileHash -LiteralPath $f -Algorithm SHA256).Hash -ne $atteso.ToUpper()) { Remove-Item -LiteralPath $f -Force -ErrorAction SilentlyContinue; EsitoFm 'errore' 'il file scaricato non corrisponde all impronta'; return }
  $orma = { try { $i = Get-Item -LiteralPath $fm -ErrorAction Stop; "$($i.LastWriteTimeUtc.Ticks)/$($i.Length)" } catch { "" } }
  $ormaPrima = & $orma
  Scrivi "installo FastmediaAssistenza $rel (impronta controllata)"
  # come il comando: "--silent-install" tiene ID, chiave, server e password (configurazione del servizio); niente -Wait,
  # si aspetta che non resti nessun processo "--silent-install" (al massimo 10 minuti)
  $pr = Start-Process -FilePath $f -ArgumentList "--silent-install" -PassThru
  for ($i = 0; $i -lt 300; $i++) {
    Start-Sleep -Seconds 2
    if (-not $pr.HasExited) { continue }
    if (-not @(Get-CimInstance Win32_Process -Filter "Name LIKE 'FastmediaAssistenza%'" -ErrorAction SilentlyContinue | Where-Object { "$($_.CommandLine)" -match '--silent-install' }).Count) { break }
  }
  for ($i = 0; $i -lt 30 -and -not ((VersioneRD) -eq $base -and (Get-Service -Name FastmediaAssistenza -ErrorAction SilentlyContinue)); $i++) { Start-Sleep -Seconds 2 }
  Start-Sleep -Seconds 5
  try { Start-Service -Name FastmediaAssistenza -ErrorAction SilentlyContinue } catch {}
  Remove-Item -LiteralPath $f -Force -ErrorAction SilentlyContinue
  $id2 = ""
  for ($i = 0; $i -lt 10 -and -not $id2; $i++) { try { $id2 = ((& $fm --get-id | Out-String).Trim()) -replace '[^0-9]', '' } catch {}; if (-not $id2) { Start-Sleep -Seconds 3 } }
  $ormaDopo = & $orma
  if ((VersioneRD) -eq $base -and $ormaDopo -and $ormaDopo -ne $ormaPrima) {
    # installato: il segno si riscrive da zero (mai dentro un file collegato), solo in una cartella di SYSTEM o Administrators
    $cart = Split-Path -Parent $segnoRel
    if (Fidata $cart) {
      try { [IO.File]::Delete($segnoRel); [IO.File]::WriteAllText($segnoRel, $rel) } catch { Scrivi "segno della release non scritto: $($_.Exception.Message)" }
    } else { Scrivi "segno della release non scritto: cartella $cart mancante o non di un amministratore" }
    if ($id2 -and $id -and $id2 -ne $id) { EsitoFm 'errore' "aggiornato ma l'ID e' cambiato ($id -> $id2)" }
    elseif (-not $id2) { EsitoFm 'errore' "aggiornato ma l'ID non si legge" }
    else { EsitoFm 'ok' "da $(if ($relFm) { $relFm } else { $verRD })" }
  } else { EsitoFm 'errore' "installazione non riuscita (versione $(VersioneRD), file $(if ($ormaDopo -ne $ormaPrima) { 'cambiato' } else { 'non cambiato' }))" }
  } catch { EsitoFm 'errore' "errore imprevisto: $($_.Exception.Message)" }
  return
}
if (-not $v) { Scrivi "dati mandati (RustDesk $verRD)"; return }
function Esito($stato, $det) {
  Scrivi "aggiornamento a $($v): $stato $det"
  try { Manda @{ sede = $sede; giro = $giroVer; id = $id; segreto = $seg; sistema = 'windows'; versione = (VersioneRD); esito = @{ stato = $stato; versione = $v; dettaglio = "$det" } } | Out-Null } catch {}
}
# solo cifre ASCII e niente a capo in fondo (in .NET \d accetta anche altre cifre e $ accetta un a capo finale)
if ($v -cnotmatch '^[0-9]{1,3}\.[0-9]{1,3}\.[0-9]{1,3}\z') { $v = ""; Esito 'errore' 'versione non valida'; return }
if (-not $verRD) { Esito 'errore' 'versione installata non letta'; return }
if ([version]$v -le [version]$verRD) { Scrivi "versione $v non piu' nuova di $($verRD): niente"; return }
try {
$conn = @(Get-CimInstance Win32_Process -Filter "Name='rustdesk.exe'" -ErrorAction SilentlyContinue | Where-Object { "$($_.CommandLine)" -match '--(cm|connect|file-transfer|port-forward|rdp|view-camera|terminal)\b' })
if ($conn.Count) { Esito 'rimandato' 'collegamento in corso'; return }
$nome = $(if ($msi) { "rustdesk-$v-x86_64.msi" } else { "rustdesk-$v-x86_64.exe" })
$atteso = "$($risp.impronte.$nome)"
if ($atteso -notmatch '^[0-9a-fA-F]{64}$') { Esito 'errore' "impronta di $nome mancante"; return }
$agg = Join-Path $dir "aggiornamento"
New-Item -ItemType Directory -Force -Path $agg | Out-Null
$env:TEMP = $agg; $env:TMP = $agg   # lavoro 68, precauzione: C:\Windows\Temp la scrivono anche gli utenti
$f = Join-Path $agg $nome
Remove-Item -LiteralPath $f -Force -ErrorAction SilentlyContinue
try { Invoke-WebRequest -Uri "https://github.com/rustdesk/rustdesk/releases/download/$v/$nome" -OutFile $f -UseBasicParsing -TimeoutSec 600 } catch { Esito 'errore' 'download non riuscito'; return }
if ((Get-FileHash -LiteralPath $f -Algorithm SHA256).Hash -ne $atteso.ToUpper()) { Remove-Item -LiteralPath $f -Force -ErrorAction SilentlyContinue; Esito 'errore' 'il file scaricato non corrisponde all impronta'; return }
$firma = Get-AuthenticodeSignature -LiteralPath $f
if ($firma.Status -ne 'Valid') { Remove-Item -LiteralPath $f -Force -ErrorAction SilentlyContinue; Esito 'errore' "firma di Windows non valida ($($firma.Status))"; return }
Scrivi "installo $nome (firmato da $($firma.SignerCertificate.Subject))"
$codice = ""
try {
  if ($msi) { $pr = Start-Process -FilePath msiexec.exe -ArgumentList "/i `"$f`" /qn /norestart" -Wait -PassThru; $codice = $pr.ExitCode }
  else {   # niente -Wait: aspetterebbe anche il RustDesk "--tray" che l'aggiornamento riapre (resterebbe fermo per sempre)
    # il file scaricato apre un secondo rustdesk.exe con "--update" ed esce subito: si aspetta che non ne resti nessuno
    $pr = Start-Process -FilePath $f -ArgumentList "--update" -PassThru
    if ($pr.WaitForExit(600000)) { $codice = $pr.ExitCode } else { $codice = 'non finito in 10 minuti' }
    for ($i = 0; $i -lt 150; $i++) {
      if (-not @(Get-CimInstance Win32_Process -Filter "Name LIKE 'rustdesk%'" -ErrorAction SilentlyContinue | Where-Object { "$($_.CommandLine)" -match '\s--update\b' }).Count) { break }
      Start-Sleep -Seconds 2
    }
  }
} catch { $codice = $_.Exception.Message }
for ($i = 0; $i -lt 90 -and (VersioneRD) -ne $v; $i++) { Start-Sleep -Seconds 2 }
Start-Sleep -Seconds 5
try { Start-Service -Name RustDesk -ErrorAction SilentlyContinue } catch {}
Remove-Item -LiteralPath $f -Force -ErrorAction SilentlyContinue
$id2 = ""
for ($i = 0; $i -lt 10 -and -not $id2; $i++) { try { $id2 = ((& $exe --get-id | Out-String).Trim()) -replace '[^0-9]', '' } catch {}; if (-not $id2) { Start-Sleep -Seconds 3 } }
if ((VersioneRD) -eq $v) {
  if ($id2 -and $id -and $id2 -ne $id) { Esito 'errore' "aggiornato ma l'ID e' cambiato ($id -> $id2)" } else { Esito 'ok' "da $verRD" }
} else { Esito 'errore' "installazione non riuscita (codice $codice)" }
} catch { Esito 'errore' "errore imprevisto: $($_.Exception.Message)" }
