# Fastmedia Assistenza Remota - disinstallazione dall'MSI (non negli aggiornamenti). Gira come SYSTEM.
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
Scrivi "Disinstallo"
$pronto = $true   # senza una cartella chiusa non si lancia niente come SYSTEM: si tolgono solo le nostre cose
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
  $pronto = $false
}
try { Get-ScheduledTask -TaskName 'Fastmedia Assistenza - controllo giornaliero' -ErrorAction Stop | Unregister-ScheduledTask -Confirm:$false; Scrivi "tolto il controllo giornaliero" } catch {}
$exe = Join-Path $env:ProgramFiles "RustDesk\rustdesk.exe"
$segno = Join-Path $env:ProgramData "Fastmedia\rustdesk-da-msi.txt"
# si toglie RustDesk solo se l'ha installato questo MSI, e mai se e' stato installato col suo MSI ufficiale (lo farebbe con
# un secondo msiexec dentro la nostra transazione: errore 1618). Un RustDesk che il cliente aveva gia' resta.
$daMsiUfficiale = $false
try { $daMsiUfficiale = ((Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\RustDesk' -ErrorAction Stop).WindowsInstaller -eq 1) } catch {}
$tolto = $false
if ($pronto -and (Test-Path -LiteralPath $segno) -and -not $daMsiUfficiale -and (Test-Path -LiteralPath $exe)) {
  $p = Start-Process -FilePath $exe -ArgumentList "--uninstall" -PassThru
  $null = $p.WaitForExit(120000)
  $tolto = $true
  Scrivi "RustDesk disinstallato"
} else { Scrivi "RustDesk lasciato (non installato da questo MSI)" }
Remove-Item -LiteralPath $segno -Force -ErrorAction SilentlyContinue
# lavoro 59: FastmediaAssistenza si toglie solo se l'ha installato questo MSI su un PC senza programmi di assistenza
# (se ha preso il posto di un RustDesk del cliente resta: come la Decisione 52)
$fmExe = Join-Path $env:ProgramFiles "FastmediaAssistenza\FastmediaAssistenza.exe"
$segnoFm = Join-Path $env:ProgramData "Fastmedia\fastmediaassistenza-da-msi.txt"
$toltoFm = $false
if ($pronto -and (Test-Path -LiteralPath $segnoFm) -and (Test-Path -LiteralPath $fmExe)) {
  $toltoFm = $true
  $p = Start-Process -FilePath $fmExe -ArgumentList "--uninstall" -PassThru
  $null = $p.WaitForExit(120000)
  # «--uninstall» lancia la disinstallazione ed esce: il programma sparisce dopo (prima toglie la stampante remota)
  for ($i = 0; $i -lt 90 -and (Test-Path -LiteralPath $fmExe); $i++) { Start-Sleep -Seconds 2 }
  if (Test-Path -LiteralPath $fmExe) { Scrivi "FastmediaAssistenza: disinstallazione avviata, non ancora finita dopo 3 minuti" } else { Scrivi "FastmediaAssistenza disinstallato" }
  Remove-Item -LiteralPath (Join-Path $env:ProgramData "Fastmedia\programma-release.txt") -Force -ErrorAction SilentlyContinue
}
Remove-Item -LiteralPath $segnoFm -Force -ErrorAction SilentlyContinue
Remove-Item -LiteralPath (Join-Path $env:ProgramData "Fastmedia\configurazione-sede.txt") -Force -ErrorAction SilentlyContinue
# collegamenti Fastmedia (11/12/2026); l'icona sta nella cartella dell'MSI, che msiexec toglie da solo; quella che il
# comando dell'accesso diretto scarica in ProgramData si toglie qui
Remove-Item -LiteralPath (Join-Path $env:ProgramData "Fastmedia\fastmedia.ico") -Force -ErrorAction SilentlyContinue
$fmMenu = Join-Path $env:ProgramData "Microsoft\Windows\Start Menu\Programs"; $fmDesk = Join-Path $env:PUBLIC "Desktop"
try {
  $fmSh = New-Object -ComObject WScript.Shell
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
} catch { Scrivi "collegamenti di prima non tolti: $($_.Exception.Message)" }
# FastmediaAssistenza che resta (aveva preso il posto del programma del cliente) tiene il suo collegamento; un RustDesk del cliente
# che resta riprende il nome suo
if ($toltoFm -or -not (Test-Path -LiteralPath $fmExe)) {
  foreach ($fmDir in @($fmMenu, $fmDesk)) { Remove-Item -LiteralPath (Join-Path $fmDir "Assistenza Fastmedia.lnk") -Force -ErrorAction SilentlyContinue }
  if (-not $tolto -and (Test-Path -LiteralPath $exe)) {
    try {
      $fmSh = New-Object -ComObject WScript.Shell
      foreach ($fmDir in @($fmMenu, $fmDesk)) { $fmV = Join-Path $fmDir "RustDesk.lnk"; if (Test-Path -LiteralPath $fmV) { continue }; $fmL = $fmSh.CreateShortcut($fmV); $fmL.TargetPath = $exe; $fmL.WorkingDirectory = (Split-Path -Parent $exe); $fmL.Save() }
    } catch { Scrivi "collegamento di RustDesk non rimesso: $($_.Exception.Message)" }
  }
}
$fmP = (Join-Path $env:ProgramData "Microsoft\Windows\Start Menu\Programs\Fastmedia Hub.url")
if ($fmP) { Remove-Item -LiteralPath $fmP -Force -ErrorAction SilentlyContinue }
exit 0
