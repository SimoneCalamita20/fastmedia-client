# Prove di sicurezza dell'MSI unico, con un utente NON amministratore (runner gia' isolato: prove/isola.ps1).
# Controlla che chi non e' amministratore non possa far girare niente come SYSTEM: argomenti malformati rifiutati,
# riparazione/reinstallazione fermate, cartella di SYSTEM non scrivibile da un utente. Usa i byte DA PUBBLICARE
# (msi-release), cosi' si prova proprio quello che andra' ai clienti. Dati tutti finti.
$ErrorActionPreference = "Stop"; $ProgressPreference = "SilentlyContinue"
$errori = @(); $giro = 0
$log = "$env:windir\Temp\fastmedia-rustdesk.log"
$rd = "$env:ProgramFiles\RustDesk\rustdesk.exe"
$exe = "$env:ProgramFiles\Fastmedia Installazione\FastmediaInstalla.exe"   # 3.0.7 (lavoro 81): cartella nuova
$stato = "$env:ProgramData\Fastmedia"
$rel = "msi-release\Fastmedia-Assistenza.msi"   # byte da pubblicare
$n = @{}; python prove/nomi-msi.py | ForEach-Object { $k, $v = $_ -split '=', 2; $n[$k] = $v }
function Esito($t, $ok, $extra = "") { if ($ok) { Write-Host "PASSA    $t" } else { Write-Host "FALLISCE $t  [$extra]"; $script:errori += $t } }
New-Item -ItemType Directory -Force registri | Out-Null

# --- un utente normale (non amministratore) e un modo per lanciargli le cose
$pw = "Pv1!" + [guid]::NewGuid().ToString("N").Substring(0, 16)
$sec = ConvertTo-SecureString $pw -AsPlainText -Force
Get-LocalUser normale -EA SilentlyContinue | Remove-LocalUser -EA SilentlyContinue
New-LocalUser normale -Password $sec -PasswordNeverExpires -AccountNeverExpires -EA Stop | Out-Null
Add-LocalGroupMember -SID S-1-5-32-545 -Member normale -EA SilentlyContinue   # «Users», non amministratore
$cred = New-Object Management.Automation.PSCredential("$env:COMPUTERNAME\normale", $sec)
$lav = "C:\lav"; New-Item -ItemType Directory -Force $lav | Out-Null; icacls $lav /grant "*S-1-5-32-545:(OI)(CI)M" | Out-Null
function Come-Normale($file, $argomenti, $secondi = 240) {
  # lancia come l'utente normale, aspetta, restituisce il codice di uscita (9999 = non finito)
  $p = Start-Process $file -ArgumentList $argomenti -Credential $cred -WorkingDirectory $lav -PassThru -WindowStyle Hidden -LoadUserProfile -EA Stop
  $null = $p.Handle
  if (-not $p.WaitForExit($secondi * 1000)) { Stop-Process -Id $p.Id -Force -EA SilentlyContinue; return 9999 }
  $p.ExitCode
}
function MsiAdmin($argomenti, $nome) {
  $script:giro++; $f = "registri\{0:00}-admin.log" -f $giro
  $p = Start-Process msiexec.exe -ArgumentList "$argomenti /qn /l*v $lav\m.log" -PassThru -Wait
  Copy-Item "$lav\m.log" $f -EA SilentlyContinue; Write-Host "----- (admin) $nome -> $($p.ExitCode)"; $p.ExitCode
}
function MsiNormale($argomenti, $nome) {
  $script:giro++; Copy-Item "$lav\m.log" "$lav\prima.log" -EA SilentlyContinue
  $c = Come-Normale "msiexec.exe" "$argomenti /qn /l*v $lav\m.log"
  Copy-Item "$lav\m.log" ("registri\{0:00}-normale.log" -f $giro) -EA SilentlyContinue
  Write-Host "----- (utente normale) $nome -> $c"; $c
}
function Proprieta($f) {
  @("AdminUser", "Privileged", "MsiRunningElevated", "RestrictedUserControl", "MSIUSEREALADMINDETECTION", "FmSoloAdmin", "FmGen") | ForEach-Object {
    $m = Select-String -Path $f -Pattern "property. Its value is|$_" -EA SilentlyContinue | Select-String $_ | Select-Object -First 1
    if ($m) { Write-Host ("   {0}: {1}" -f $_, ($m.Line.Trim() -replace '.*property','property')) } }
}
function ChiaveRd { $t = Get-Content -Raw "$env:windir\ServiceProfiles\LocalService\AppData\Roaming\RustDesk\config\RustDesk2.toml" -EA SilentlyContinue; [regex]::Match("$t", "(?m)^\s*key\s*=\s*['""]([^'""]*)").Groups[1].Value }
function Prodotto { @(Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\*' -EA SilentlyContinue | Where-Object { $_.DisplayName -like 'Fastmedia*' -and $_.WindowsInstaller -eq 1 })[0].PSChildName }
Copy-Item $rel "$lav\rel.msi" -Force   # leggibile anche dall'utente normale

# === 1) la cartella di SYSTEM non deve essere scrivibile da un utente: la pianto prima, poi deve restare blindata
Come-Normale "cmd.exe" "/c mkdir `"$stato`" & echo piantato > `"$stato\piantato.txt`"" 30 | Out-Null
$primaPiantato = Test-Path "$stato\piantato.txt"

# === 1b) confronto, senza giudizio: un MSI senza azioni nostre. Windows da solo lascia riparare un utente normale?
Copy-Item "msi\vecchio.msi" "$lav\vecchio.msi" -Force
MsiAdmin "/i `"$lav\vecchio.msi`"" "confronto: MSI senza azioni nostre" | Out-Null
$cv = MsiNormale "/fomus `"$lav\vecchio.msi`"" "confronto: riparazione da utente normale"
$tv = "$(Get-Content -Raw ("registri\{0:00}-normale.log" -f $giro) -EA SilentlyContinue)"
Write-Host "CONFRONTO: riparazione da utente normale di un MSI senza il nostro blocco -> $cv; InstallInitialize=$($tv -match 'Doing action: InstallInitialize') InstallFinalize=$($tv -match 'Doing action: InstallFinalize')"
$tv -split "`r?`n" | Select-String 'Credential prompt|Privileged property|InstallFiles|value 3|restituito 3' | Select-Object -First 8 | ForEach-Object { Write-Host "  | $_" }
MsiAdmin "/x `"$lav\vecchio.msi`"" "confronto: disinstalla" | Out-Null

# === 2) prima installazione «generica» come amministratore (SYSTEM), senza console: cattura delle proprieta'
$ok0 = (MsiAdmin "/i `"$lav\rel.msi`" GENERICO=1" "installa generico (admin)") -eq 0
Esito "installazione generica da amministratore: uscita 0 (byte da pubblicare)" $ok0
Esito "RustDesk installato" (Test-Path $rd)
Write-Host "Proprieta' viste da amministratore/SYSTEM:"; Proprieta ("registri\{0:00}-admin.log" -f $giro)
# la cartella di stato ora deve essere solo di SYSTEM/Administrators: nessun diritto a Users o all'utente normale
$prop = (Get-Acl $stato).Owner
Esito "ProgramData\Fastmedia appartiene a SYSTEM o Administrators" ($prop -match 'SYSTEM|Administrators') $prop
Esito "il file piantato dall'utente prima dell'installazione non e' piu' nella cartella" ($primaPiantato -and -not (Test-Path "$stato\piantato.txt"))
$acl = (Get-Acl $stato).Access | Where-Object { $_.IdentityReference -match 'Users|Everyone|Authenticated|normale' -and $_.AccessControlType -eq 'Allow' }
Esito "ProgramData\Fastmedia blindata: nessun diritto a utenti normali" (-not $acl) (($acl | ForEach-Object { $_.IdentityReference }) -join ', ')
Esito "l'utente normale non puo' scrivere nella cartella" ($primaPiantato -and ((Come-Normale "cmd.exe" "/c echo ancora > `"$stato\piantato.txt`"" 30) -ne 0))

# === 3) argomenti malformati, lanciati da AMMINISTRATORE: da utente normale il 1603 arriverebbe comunque per i permessi e non
# direbbe niente. Deve fermarli il controllo degli argomenti, e lo si legge nel registro.
$chiavePrima = ChiaveRd
$malformati = @(
  @("generico virgoletta+iniezione", 'installa --generico "1"" --sede X --msi Y" --programma rustdesk.exe'),
  @("argomento sconosciuto", 'installa --generico 1 --pippo ciao'),
  @("argomento ripetuto", 'installa --generico 1 --generico 1'),
  @("argomento senza valore", 'installa --generico'),
  @("valore fuori formato", 'installa --generico 2'),
  @("impronta finta", 'installa --impronta nonvalida --generico 1'))
$tuttiFermati = $true
foreach ($m in $malformati) {
  $prima = @(Get-Content $log -EA SilentlyContinue).Count
  $c = (Start-Process $exe -ArgumentList $m[1] -PassThru -Wait -WindowStyle Hidden).ExitCode
  $nuove = @(Get-Content $log -EA SilentlyContinue | Select-Object -Skip $prima)
  Write-Host "   $($nuove -join ' / ')"
  if ($c -ne 1603 -or $nuove.Count -ne 1 -or $nuove[0] -notmatch 'FERMO: (Riga di comando malformata|Argomento |Valore non valido)') { $tuttiFermati = $false;   # una riga sola nel registro: fermato prima di fare qualunque cosa
    Write-Host "   NON fermato: $($m[0]) -> $c" } else { Write-Host "   fermato ($c): $($m[0])" }
}
Esito "argomenti malformati: il programma si ferma sempre (nessuno va a buon fine)" $tuttiFermati
Esito "RustDesk non toccato dagli argomenti malformati" ((ChiaveRd) -eq $chiavePrima)

# === 4) l'utente normale prova a riparare / reinstallare: niente deve girare come SYSTEM su sua richiesta (azione FmSoloAdmin)
$codice = Prodotto
$righePrima = @(Get-Content $log -EA SilentlyContinue).Count
$cRip = MsiNormale "/fomus `"$lav\rel.msi`"" "riparazione da utente normale"
$cRein = MsiNormale "/i $codice REINSTALL=ALL REINSTALLMODE=omus GENERICO=1" "reinstallazione da utente normale"
# stesso MSI rinominato con un'altra sede (cambio di server chiesto da un utente normale)
Copy-Item $rel "$lav\Fastmedia-Assistenza-Sede-B-licensed-$($n.dedicata).msi" -Force
$cSede = MsiNormale "/i `"$lav\Fastmedia-Assistenza-Sede-B-licensed-$($n.dedicata).msi`"" "cambio sede da utente normale"
Write-Host "Proprieta' viste in una riparazione chiesta dall'utente normale:"; Proprieta ("registri\{0:00}-normale.log" -f $giro)
# deve averle fermate la nostra azione FmSoloAdmin (non un errore qualsiasi), e FmInstalla non deve essere partita
$nessunSystem = $true
foreach ($k in ($giro - 2)..$giro) {
  $testo = "$(Get-Content -Raw ("registri\{0:00}-normale.log" -f $k) -EA SilentlyContinue)"
  $fermata = $testo -match 'Doing action: FmSoloAdmin'; $partita = $testo -match 'Doing action: FmInstalla'
  Write-Host "   registro $k : FmSoloAdmin=$fermata FmInstalla=$partita"
  if (-not $fermata -or $partita) { $nessunSystem = $false }
}
if (@($cRip, $cRein, $cSede | Where-Object { $_ -ne 1603 }).Count) { $nessunSystem = $false }
$righeDopo = @(Get-Content $log -EA SilentlyContinue).Count
Esito "il programma di SYSTEM non ha scritto niente durante i tentativi dell'utente" ($righeDopo -eq $righePrima) "$righePrima -> $righeDopo"
Esito "riparazione, reinstallazione e cambio sede da utente normale: tutte fermate (niente come SYSTEM)" $nessunSystem "rip=$cRip rein=$cRein sede=$cSede"
Esito "RustDesk resta collegato alla stessa sede dopo i tentativi dell'utente" ((ChiaveRd) -eq $chiavePrima) (ChiaveRd)
Write-Host "Codici di msiexec dell'utente normale: riparazione=$cRip reinstallazione=$cRein cambio-sede=$cSede"
# 3.0.7 (Decisione 91, lavoro 81): il messaggio del blocco spiega le due strade (App installate, PowerShell come amministratore).
# Dalla tabella dei byte da pubblicare e dal registro della riparazione fermata (la finestra vera non si vede sul runner)
$wi = New-Object -ComObject WindowsInstaller.Installer
$db = $wi.GetType().InvokeMember("OpenDatabase", "InvokeMethod", $null, $wi, @("$PWD\$rel", 0))
$q = $db.GetType().InvokeMember("OpenView", "InvokeMethod", $null, $db, @("SELECT ``Target`` FROM ``CustomAction`` WHERE ``Action`` = 'FmSoloAdmin'"))
$q.GetType().InvokeMember("Execute", "InvokeMethod", $null, $q, $null) | Out-Null
$r = $q.GetType().InvokeMember("Fetch", "InvokeMethod", $null, $q, $null)
$testoBlocco = if ($r) { $r.GetType().InvokeMember("StringData", "GetProperty", $null, $r, @(1)) } else { "" }
$q.GetType().InvokeMember("Close", "InvokeMethod", $null, $q, $null) | Out-Null; $q = $null; $db = $null; [GC]::Collect()
Write-Host "Testo del blocco ($($testoBlocco.Length) caratteri): $testoBlocco"
Esito "testo del blocco: App installate e PowerShell come amministratore, al massimo 255 caratteri" ($testoBlocco -match 'App installate' -and $testoBlocco -match 'PowerShell come amministratore' -and $testoBlocco.Length -le 255) $testoBlocco
$regRip = "$(Get-Content -Raw ("registri\{0:00}-normale.log" -f ($giro - 2)) -EA SilentlyContinue)"
Esito "riparazione fermata: nel registro il testo nuovo intero" ($regRip.Contains($testoBlocco) -and $testoBlocco.Length -gt 100) (($regRip -split "`r?`n" | Select-String 'App installate|FmSoloAdmin' | Select-Object -First 4) -join ' / ')

# === 4b) icona scaricata da un comando di prima, in una cartella coi permessi normali; poi un MSI che trova gia' il programma e
# finisce senza rifare i collegamenti: la cartella si chiude, ma l'icona dei collegamenti che ci sono deve restare leggibile
# si prova come fa Windows col collegamento (PrivateExtractIcons). Non con «type» di cmd: quello prima elenca la cartella, che e'
# chiusa, e dice «Access is denied» anche se il file si legge
Set-Content "$lav\icona.ps1" @'
param($f)
Add-Type -Namespace FM -Name Ico -MemberDefinition '[DllImport("user32.dll", CharSet = CharSet.Unicode)] public static extern uint PrivateExtractIconsW(string f, int i, int x, int y, IntPtr[] h, uint[] id, uint n, uint flags);'
$h = New-Object IntPtr[] 1; $id = New-Object uint32[] 1
$n = [FM.Ico]::PrivateExtractIconsW($f, 0, 32, 32, $h, $id, 1, 0)
if ($n -eq 1 -and $h[0] -ne [IntPtr]::Zero) { exit 0 } else { exit 5 }
'@ -Encoding ASCII
function Icona-Normale($f) { Come-Normale "powershell.exe" "-NoProfile -ExecutionPolicy Bypass -File $lav\icona.ps1 $f" 60 }
icacls $stato /reset /T | Out-Null; Remove-Item "$stato\fastmedia.ico" -Force -EA SilentlyContinue
[IO.File]::WriteAllBytes("$stato\fastmedia.ico", [IO.File]::ReadAllBytes("$env:ProgramFiles\Fastmedia Installazione\fastmedia.ico"))
Esito "confronto: icona del comando di prima, si vede" ((Icona-Normale "$stato\fastmedia.ico") -eq 0)
$cGen = MsiAdmin "/i `"$lav\rel.msi`" GENERICO=1" "generico, programma gia' presente"
Esito "dopo un MSI che non rifa' i collegamenti l'icona si vede ancora" ($cGen -eq 0 -and (Get-Acl $stato).AreAccessRulesProtected -and (Icona-Normale "$stato\fastmedia.ico") -eq 0) $cGen

# === 5) il codice dell'accesso diretto: dove lo puo' leggere un utente normale?
Set-Content "$lav\cerca.cmd" @'
@echo off
del C:\lav\trovato.txt 2>nul
reg query HKLM\SOFTWARE\Fastmedia /s /f %1 >nul 2>nul && echo chiave-Fastmedia>>C:\lav\trovato.txt
reg query HKLM\SOFTWARE\Classes\Installer /s /f %1 >nul 2>nul && echo Classes-Installer>>C:\lav\trovato.txt
reg query HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\Installer /s /f %1 >nul 2>nul && echo CurrentVersion-Installer>>C:\lav\trovato.txt
reg query HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall /s /f %1 >nul 2>nul && echo Uninstall>>C:\lav\trovato.txt
wevtutil qe Application "/q:*[System[Provider[@Name='MsiInstaller']]]" /f:text 2>nul | findstr /l /c:%1 >nul && echo registro-eventi>>C:\lav\trovato.txt
findstr /l /c:%1 C:\Windows\Temp\fastmedia-rustdesk.log >nul 2>nul && echo registro-nostro>>C:\lav\trovato.txt
findstr /s /l /m /c:%1 C:\ProgramData\Fastmedia\* >nul 2>nul && echo ProgramData>>C:\lav\trovato.txt
exit /b 0
'@ -Encoding ASCII
function Cerca($testo) { Come-Normale "cmd.exe" "/c $lav\cerca.cmd $testo" 120 | Out-Null; $r = @(Get-Content "$lav\trovato.txt" -EA SilentlyContinue | % Trim); Remove-Item "$lav\trovato.txt" -EA SilentlyContinue; $r }
$reg = "HKLM:\SOFTWARE\Fastmedia\Assistenza"
# chiave lasciata da una versione di prima, coi permessi normali: qui l'utente la legge (confronto: la ricerca funziona)
Remove-Item $reg -Recurse -EA SilentlyContinue; New-Item $reg -Force | Out-Null; Set-ItemProperty $reg Sede "valorediprovadiprima12345"
$c = @(Cerca "valorediprovadiprima12345"); Esito "confronto: coi permessi di prima l'utente normale legge la chiave" ($c -contains "chiave-Fastmedia") ($c -join ', ')
Esito "FMSEDE da amministratore: uscita 0" ((MsiAdmin "/i `"$lav\rel.msi`" FMSEDE=$($n.terza)" "installa con FMSEDE") -eq 0)
$lf = "registri\{0:00}-admin.log" -f $giro; $tf = "$(Get-Content -Raw $lf)"
Esito "collegato alla sede C e sede ricordata" ((ChiaveRd) -eq $n.chiaveC -and (Get-ItemProperty $reg -Name Sede -EA SilentlyContinue).Sede -eq $n.terza) (ChiaveRd)
$tf -split "`r?`n" | Select-String 'FMSEDE|CustomActionSchedule\(Action=FmInstalla' | Select-Object -First 12 | ForEach-Object { Write-Host "  | $("$_".Replace($n.terza, '<TESTO DELLA SEDE>'))" }
Esito "registro completo di msiexec: il testo della sede non c'e'" ($tf -match 'FmInstalla' -and $tf -match 'FMSEDE' -and -not $tf.Contains($n.terza))
$c = @(Cerca $n.terza); Esito "con FMSEDE un utente normale non trova il codice da nessuna parte" (-not $c.Count) ($c -join ', ')
$a = Get-Acl $reg; Esito "chiave di registro: solo SYSTEM e Administrators" ($a.AreAccessRulesProtected -and -not @($a.Access | Where-Object { $_.IdentityReference -notmatch 'SYSTEM|Administrators' }).Count) (@($a.Access | % { "$($_.IdentityReference)" }) -join ', ')
# codice nel NOME del file (pagina download): Windows tiene il nome del file. La stessa ricerca deve trovarlo
# (installazione da capo: se il prodotto c'e' gia' resta il nome del file di prima)
Esito "disinstallazione: uscita 0" ((MsiAdmin "/x $codice" "disinstalla") -eq 0)
Esito "disinstallando si toglie anche la chiave di registro" (-not (Test-Path $reg))
for ($i = 0; $i -lt 60 -and (Test-Path $rd); $i++) { Start-Sleep 2 }; Start-Sleep 5
Esito "MSI col codice nel nome: uscita 0" ((MsiAdmin "/i `"$lav\Fastmedia-Assistenza-Sede-B-licensed-$($n.dedicata).msi`"" "codice nel nome del file") -eq 0)
$tn = "$(Get-Content -Raw ("registri\{0:00}-admin.log" -f $giro))"
$c = @(Cerca $n.dedicata); Write-Host "CODICE NEL NOME DEL FILE, un utente normale lo trova in: $($c -join ', '); nel registro di msiexec: $($tn.Contains($n.dedicata))"
Esito "confronto: col codice nel nome la stessa ricerca lo trova" ($c.Count -gt 0 -and $tn.Contains($n.dedicata))
Esito "ma non nella nostra chiave, nel nostro registro o in ProgramData" (-not @($c | Where-Object { $_ -in 'chiave-Fastmedia', 'registro-nostro', 'ProgramData' }).Count) ($c -join ', ')

# === 6) il comando dell'accesso diretto di oggi, rilanciato dopo l'MSI: l'icona del collegamento si deve vedere
[IO.File]::WriteAllText("$PWD\risposte.json", '{"registra":{"ok":true,"giro":false}}')
$console = Start-Process python -ArgumentList "prove/console-msi.py" -PassThru -NoNewWindow; Start-Sleep 3
Esito "MSI della sede del comando: uscita 0" ((MsiAdmin "/x $codice" "disinstalla") -eq 0)
for ($i = 0; $i -lt 60 -and (Test-Path $rd); $i++) { Start-Sleep 2 }; Start-Sleep 5
Esito "MSI della sede del comando: installato" ((MsiAdmin "/i `"$lav\rel.msi`" FMSEDE=$($n.sede59)" "sede del comando") -eq 0 -and (Test-Path $rd)); $codice = Prodotto
Write-Host "===== comando ====="; & ([scriptblock]::Create((Get-Content -Raw prove/comando-spento.ps1))) *>&1 | ForEach-Object { Write-Host "  | $_" }; Write-Host "==================="
$ico = ((New-Object -ComObject WScript.Shell).CreateShortcut("$env:ProgramData\Microsoft\Windows\Start Menu\Programs\Assistenza Fastmedia.lnk").IconLocation) -replace ',\d+$', ''
$regOk = @(Get-Content ricevuti.jsonl -EA SilentlyContinue | Where-Object { $_ -match '/registra' }).Count
Esito "comando rilanciato dopo l'MSI: registrato" ($regOk -eq 1) $regOk
$lnkIco = Icona-Normale $ico
Esito "un utente normale estrae l'icona del collegamento" ($ico -eq "$stato\fastmedia.ico" -and $lnkIco -eq 0) "$ico -> $lnkIco"
# confronto: la stessa icona coi permessi della cartella, com'era prima della correzione, non deve riuscire
[IO.File]::WriteAllBytes("$stato\controllo.ico", [IO.File]::ReadAllBytes($ico)); $cIco = Icona-Normale "$stato\controllo.ico"
Esito "confronto: icona coi permessi di prima, l'utente normale non la estrae" ($cIco -eq 5) $cIco
Remove-Item "$stato\controllo.ico" -Force
Stop-Process -Id $console.Id -Force -EA SilentlyContinue

# === pulizia: tolgo il prodotto (da amministratore)
if ($codice) { MsiAdmin "/x $codice" "disinstalla" | Out-Null }
# dopo la disinstallazione una cartella chiusa rimasta li' nasconderebbe l'icona al prossimo comando
Esito "dopo la disinstallazione: cartella tolta, o icona ancora leggibile" (-not (Test-Path $stato) -or ((Test-Path "$stato\fastmedia.ico") -and (Icona-Normale "$stato\fastmedia.ico") -eq 0)) (@(Get-ChildItem $stato -Force -EA SilentlyContinue | % Name) -join ', ')

Write-Host ""
if ($errori.Count) { Write-Host "PROVE DI SICUREZZA FALLITE: $($errori.Count)"; $errori | ForEach-Object { Write-Host " - $_" }; exit 1 }
Write-Host "Tutte le prove di sicurezza passate."
