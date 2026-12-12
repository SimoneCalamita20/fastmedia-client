# Prove di sicurezza dell'MSI unico, con un utente NON amministratore (runner gia' isolato: prove/isola.ps1).
# Controlla che chi non e' amministratore non possa far girare niente come SYSTEM: argomenti malformati rifiutati,
# riparazione/reinstallazione fermate, cartella di SYSTEM non scrivibile da un utente. Usa i byte DA PUBBLICARE
# (msi-release), cosi' si prova proprio quello che andra' ai clienti. Dati tutti finti.
$ErrorActionPreference = "Stop"; $ProgressPreference = "SilentlyContinue"
$errori = @(); $giro = 0
$log = "$env:windir\Temp\fastmedia-rustdesk.log"
$rd = "$env:ProgramFiles\RustDesk\rustdesk.exe"
$exe = "$env:ProgramFiles\Fastmedia Assistenza\FastmediaInstalla.exe"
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

# === pulizia: tolgo il prodotto (da amministratore)
if ($codice) { MsiAdmin "/x $codice" "disinstalla" | Out-Null }

Write-Host ""
if ($errori.Count) { Write-Host "PROVE DI SICUREZZA FALLITE: $($errori.Count)"; $errori | ForEach-Object { Write-Host " - $_" }; exit 1 }
Write-Host "Tutte le prove di sicurezza passate."
