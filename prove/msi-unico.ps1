# Prove su Windows dell'MSI unico (runner gia' isolato dalla produzione: prove/isola.ps1). CASO sceglie la prova.
$ErrorActionPreference = "Stop"; $ProgressPreference = "SilentlyContinue"
. ./prove/collegamenti.ps1
$errori = @(); $log = "$env:windir\Temp\fastmedia-rustdesk.log"
$rd = "$env:ProgramFiles\RustDesk\rustdesk.exe"; $fm = "$env:ProgramFiles\FastmediaAssistenza\FastmediaAssistenza.exe"
# 3.0.7 (lavoro 81): cartella dei file dell'MSI «Fastmedia Installazione»; quella delle versioni di prima non deve restare
$cartella = "$env:ProgramFiles\Fastmedia Installazione"; $vecchia = "$env:ProgramFiles\Fastmedia Assistenza"; $giu = "$env:USERPROFILE\Downloads"; New-Item -ItemType Directory -Force $giu | Out-Null
$menu = "$env:ProgramData\Microsoft\Windows\Start Menu\Programs"; $segreto = "$env:windir\System32\config\systemprofile\AppData\Local\Fastmedia\pc-segreto.txt"
$n = @{}; python prove/nomi-msi.py | ForEach-Object { $k, $v = $_ -split '=', 2; $n[$k] = $v }
function Esito($t, $ok, $extra = "") { if ($ok) { Write-Host "PASSA    $t" } else { Write-Host "FALLISCE $t  [$extra]"; $script:errori += $t } }
function Id($e) { for ($i = 0; $i -lt 20; $i++) { $x = ((& $e --get-id | Out-String).Trim()) -replace '[^0-9]', ''; if ($x) { return $x }; Start-Sleep 2 }; "" }
function Ricevuti($p) { @(Get-Content ricevuti.jsonl -EA SilentlyContinue | ForEach-Object { $_ | ConvertFrom-Json } | Where-Object { $_.path -like "*/$p" }) }
function Risposte($h) { [IO.File]::WriteAllText("$PWD\risposte.json", ($h | ConvertTo-Json -Depth 5)) }
function Chiave($app) { $t = Get-Content -Raw "$env:windir\ServiceProfiles\LocalService\AppData\Roaming\$app\config\$($app)2.toml" -EA SilentlyContinue; [regex]::Match("$t", "(?m)^\s*key\s*=\s*['""]([^'""]*)").Groups[1].Value }
function Servizio($s) { "$((Get-Service $s -EA SilentlyContinue).Status)" }
# 3.0.9 (lavoro 90, Decisione 99): passando a FastmediaAssistenza RustDesk resta installato ma fermo e disattivato, senza vassoio
# all'avvio di Windows, col segno del passaggio (data UTC e ID); lo toglie il controllo giornaliero dal giorno dopo
$segnoFermo = "$env:ProgramData\Fastmedia\rustdesk-fermo.txt"; $vassoio = "$env:ProgramData\Microsoft\Windows\Start Menu\Programs\Startup\RustDesk Tray.lnk"
function Fermo-Rd { (Test-Path $rd) -and (Servizio RustDesk) -eq "Stopped" -and "$((Get-Service RustDesk -EA SilentlyContinue).StartType)" -eq "Disabled" -and -not @(Get-Process rustdesk -EA SilentlyContinue).Count -and -not (Test-Path $vassoio) }
function Segno-Fermo($id) { "$(Get-Content -Raw $segnoFermo -EA SilentlyContinue)" -match "^\d{4}-\d\d-\d\dT\d\d:\d\d:\d\dZ $id" }
function Stato-Rd { "$(Servizio RustDesk)/$((Get-Service RustDesk -EA SilentlyContinue).StartType) programma $(Test-Path $rd) vassoio $(Test-Path $vassoio) segno '$(Get-Content -Raw $segnoFermo -EA SilentlyContinue)'" }
# 3.0.10 (lavoro 92, Decisione 101): PC dove il controllo giornaliero ha ripiegato su RustDesk (FastmediaAssistenza installato ma servizio
# disattivato, segno del ripiego). Lo stato lo fa il controllo vero: giro-v3 della release pubblicata (impronta controllata), con il
# servizio di FastmediaAssistenza rotto (percorso che non esiste, programma ancora li' con lo stesso ID), lanciato come SYSTEM
$segnoRip = "$env:ProgramData\Fastmedia\ripiego-rustdesk.txt"
function Stato-Fm { "$(Servizio FastmediaAssistenza)/$((Get-Service FastmediaAssistenza -EA SilentlyContinue).StartType) programma $(Test-Path $fm) segno del ripiego $(Test-Path $segnoRip)" }
function Percorso-Fm($pp) { $r = Invoke-CimMethod -InputObject (Get-CimInstance Win32_Service -Filter "Name='FastmediaAssistenza'") -MethodName Change -Arguments @{ PathName = $pp }; Write-Host "  percorso del servizio di FastmediaAssistenza -> $pp (esito $($r.ReturnValue))" }
function Ripiego-Del-Giro($id) {
  $gd = Split-Path $segreto; $gs = Join-Path $gd "giro.ps1"
  if (-not (Test-Path giro-v3.ps1)) { Invoke-WebRequest "https://github.com/SimoneCalamita20/fastmedia-client/releases/download/giro-v3/giro.ps1" -OutFile giro-v3.ps1 -UseBasicParsing }
  Esito "script del controllo giro-v3 della release vera (97647e37...)" ((Get-FileHash giro-v3.ps1 -Algorithm SHA256).Hash -eq '97647E37A2748B0F619194C159C48F367B855CE8EC3B8D324DDE1FA50F8DB1FA')
  Copy-Item giro-v3.ps1 $gs -Force
  [IO.File]::WriteAllText("$gd\giro.json", '{"master":"http://127.0.0.1:8800","sede":"1"}'); [IO.File]::WriteAllText("$gd\pc-id.txt", $id)
  Stop-Service FastmediaAssistenza -Force
  Percorso-Fm "C:\non-esiste\FastmediaAssistenza.exe --service"
  $righe = @(Get-Content "$gd\giro.log" -EA SilentlyContinue).Count
  $x = New-ScheduledTaskAction -Execute powershell.exe -Argument "-NoProfile -NonInteractive -ExecutionPolicy Bypass -File `"$gs`""
  Register-ScheduledTask -TaskName prova92giro -Action $x -User SYSTEM -RunLevel Highest -Force | Out-Null; Start-ScheduledTask prova92giro; Start-Sleep 3
  for ($i = 0; $i -lt 300 -and (Get-ScheduledTask prova92giro).State -ne 'Ready'; $i++) { Start-Sleep 3 }
  Write-Host "  giro: risultato $((Get-ScheduledTaskInfo prova92giro).LastTaskResult)"
  @(Get-Content "$gd\giro.log" -EA SilentlyContinue | Select-Object -Skip $righe) | ForEach-Object { Write-Host "  giro.log | $_" }
  Unregister-ScheduledTask prova92giro -Confirm:$false
  Esito "giro-v3: ripiego su RustDesk (RustDesk Running/Automatic, FastmediaAssistenza Stopped/Disabled, segno del ripiego, stesso ID)" ((Servizio RustDesk) -eq "Running" -and "$((Get-Service RustDesk).StartType)" -eq "Automatic" -and (Servizio FastmediaAssistenza) -eq "Stopped" -and "$((Get-Service FastmediaAssistenza).StartType)" -eq "Disabled" -and (Test-Path $fm) -and (Test-Path $segnoRip) -and (Id $rd) -eq $id) "$(Stato-Rd) | $(Stato-Fm)"
  Esito "giro-v3: alla console il ripiego (motivo e password)" (@(Ricevuti giro | Where-Object { $_.ripiego.motivo -match 'non parte' -and $_.ripiego.password.Length -eq 20 }).Count -ge 1)
}
# finto antivirus (lavoro 90, come Kaspersky il 17/12/2026): subito = appena c'e' FastmediaAssistenza.exe col suo servizio; password =
# alla prima «--password». Ferma il servizio, chiude i processi e sposta il file in C:\quarantena
function Antivirus($modo) {
  Start-Job -ArgumentList $fm, "$PWD\antivirus.txt", $modo { param($fm, $reg, $modo)
    $q = "C:\quarantena"; New-Item -ItemType Directory -Force $q | Out-Null; $fine = (Get-Date).AddMinutes(25)
    while ((Get-Date) -lt $fine) {
      $via = $(if ($modo -eq "password") { (Test-Path $fm) -and @(Get-CimInstance Win32_Process -Filter "Name='FastmediaAssistenza.exe' AND CommandLine LIKE '%--password%'" -EA SilentlyContinue).Count } else { (Test-Path $fm) -and (Get-Service FastmediaAssistenza -EA SilentlyContinue) })
      if ($via) {
        if ($modo -ne "password") { Start-Sleep 2 }
        Stop-Service FastmediaAssistenza -Force -NoWait -EA SilentlyContinue; & taskkill.exe /F /IM FastmediaAssistenza.exe 2>&1 | Out-Null
        try { Move-Item -LiteralPath $fm -Destination (Join-Path $q "$([guid]::NewGuid().ToString('N')).exe") -Force; Add-Content $reg "tolto $modo $(Get-Date -Format HH:mm:ss.fff)" } catch { Add-Content $reg "non tolto: $($_.Exception.Message)" }
      }
      if ($modo -ne "password") { Start-Sleep -Milliseconds 200 }
    }
  }
}
function Prodotti { @(Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\*' -EA SilentlyContinue | Where-Object { $_.DisplayName -like 'Fastmedia*' -and $_.WindowsInstaller -eq 1 }) }
function Msi($argomenti) {
  $script:giro++; $prima = @(Get-Content $log -EA SilentlyContinue).Count
  $p = Start-Process msiexec.exe -ArgumentList "$argomenti /qn FMCONSOLE=http://127.0.0.1:8800 /l*v msi.log" -PassThru
  if (-not $p.WaitForExit(900000)) { throw "msiexec fermo da 15 minuti" }
  Write-Host "----- msiexec $($argomenti -replace '.*\\','...\') -> $($p.ExitCode)"; @(Get-Content $log -EA SilentlyContinue | Select-Object -Skip $prima) | ForEach-Object { Write-Host "  | $_" }
  New-Item -ItemType Directory -Force registri | Out-Null; Copy-Item msi.log ("registri\{0:00}-{1}.log" -f $script:giro, $p.ExitCode) -EA SilentlyContinue
  $p.ExitCode
}
function File-Msi($quale, $nome) { $f = Join-Path $giu $nome; Copy-Item "msi/$quale" $f -Force; $f }
# icona dei collegamenti «Assistenza Fastmedia» (desktop e menu) e di «Fastmedia Hub»: con RustDesk stanno nella cartella dell'MSI
function Icone { $sh = New-Object -ComObject WScript.Shell; @("$env:PUBLIC\Desktop\Assistenza Fastmedia.lnk", "$menu\Assistenza Fastmedia.lnk" | Where-Object { Test-Path $_ } | ForEach-Object { $sh.CreateShortcut($_).IconLocation }) + @(Get-Content "$menu\Fastmedia Hub.url" -EA SilentlyContinue | Select-String '^IconFile=' | ForEach-Object { "$_" }) }
function Icone-In($d) { $i = @(Icone); $i.Count -eq 3 -and -not @($i | Where-Object { $_ -notlike "*$d\fastmedia.ico*" }).Count }
function Giro-Info { $t = Get-ScheduledTask -TaskName 'Fastmedia Assistenza - controllo giornaliero' -EA SilentlyContinue; if ($t) { "$($t.Actions[0].Execute) $($t.Actions[0].Arguments)" } else { "" } }
function Nessuna-Cartella { -not (Test-Path $cartella) -and -not (Test-Path $vecchia) }
# Aggiornando dalla 3.0.6 Windows Installer toglie i file della cartella vecchia ma non la cartella se il «--tray» di allora la
# tiene come cartella di lavoro (errore 2911). Dalla 3.0.7 la toglie FastmediaInstalla.exe se e' vuota, o se e' in uso la fa
# togliere a Windows al riavvio (PendingFileRenameOperations). Il runner non si riavvia: in quel caso si controlla la richiesta.
function Al-Riavvio($d) {
  # con reg.exe, non con Get-ItemProperty: .NET toglie le stringhe vuote, e una cancellazione e' proprio «percorso» + «».
  # Windows puo' mettere davanti al percorso «*1» (visto sui runner, giro 49300754690)
  $ErrorActionPreference = "Continue"   # senza il valore reg.exe scrive un errore: qui vuol dire solo «niente»
  $riga = "$(cmd.exe /d /c "reg query `"HKLM\SYSTEM\CurrentControlSet\Control\Session Manager`" /v PendingFileRenameOperations 2>nul" | Select-String 'REG_MULTI_SZ')"
  $global:LASTEXITCODE = 0
  $op = @(($riga -replace '^.*REG_MULTI_SZ\s+', '') -split '\\0')
  # cancellazione = percorso seguito da una stringa vuota; se e' l'ultima operazione reg.exe non mostra la stringa vuota finale
  for ($i = 0; $i -lt $op.Count; $i++) { if ($op[$i] -match ('^(\*\d+)?' + [regex]::Escape("\??\$d") + '$') -and ($i -eq $op.Count - 1 -or $op[$i + 1] -eq "")) { return $true } }
  Write-Host "  operazioni al riavvio: [$(@($op | Where-Object { $_ -match 'Fastmedia' }) -join ' | ')]"
  $false
}
function Vecchia-Sparita {
  if (-not (Test-Path $vecchia)) { Write-Host "  cartella vecchia: tolta subito"; return $true }
  $vuota = -not @(Get-ChildItem $vecchia -Force -EA SilentlyContinue).Count; $r = Al-Riavvio $vecchia
  Write-Host "  cartella vecchia: c'e' ancora, vuota=$vuota, da togliere al riavvio=$r"; $vuota -and $r
}
# nessun programma tiene in uso la cartella dell'MSI (prima il «--tray» la teneva come cartella di lavoro): si puo' rinominare
function Cartella-Libera { try { Rename-Item $cartella "$cartella-prova" -EA Stop; Rename-Item "$cartella-prova" (Split-Path $cartella -Leaf) -EA Stop; $true } catch { Write-Host "  cartella dell'MSI in uso: $($_.Exception.Message)"; $false } }
$pacchetti = Get-Content -Raw msi/pacchetti.json | ConvertFrom-Json
function RustDesk-Di-Prima($chiave, $setup = "") {
  # RustDesk ufficiale gia' sul PC: quello dell'MSI (pacchetti.json), o un altro programma di installazione ($setup)
  $s = "$env:TEMP\rustdesk.exe"; if ($setup) { $s = $setup } elseif (-not (Test-Path $s)) { Copy-Item "msi/programmi/$($pacchetti.rustdesk.file)" $s }
  $p = Start-Process $s "--silent-install" -PassThru
  for ($i = 0; $i -lt 90; $i++) { Start-Sleep 2; if ($p.HasExited -and (Test-Path $rd) -and (Servizio RustDesk) -eq "Running" -and -not @(Get-CimInstance Win32_Process | Where-Object { "$($_.CommandLine)" -match '--silent-install' }).Count) { break } }
  if ($chiave) {
    $j = '{"host":"altro.prova.invalid","relay":"","api":"","key":"' + $chiave + '"}'; $b = [Convert]::ToBase64String([Text.Encoding]::ASCII.GetBytes($j)).Replace('+', '-').Replace('/', '_').ToCharArray(); [array]::Reverse($b)
    & $rd --config (-join $b) | Out-Null; Start-Sleep 3
  }
  Id $rd
}
Remove-Item ricevuti.jsonl -EA SilentlyContinue
$si = @{ registra = @{ ok = $true; segreto = "segretofintodiprova12345"; giro = $false }; controlla = @{ ok = $true }; "msi-server" = @{ nostre = @(); tolte = @() } }
Risposte $si
$console = Start-Process python -ArgumentList "prove/console-msi.py" -PassThru -NoNewWindow; Start-Sleep 3
$a = "Fastmedia-Assistenza-Sede-A-licensed-$($n.interna)"

# --- lavoro 83: controllo giornaliero che aggiorna FastmediaAssistenza ---------------------------------------------------
$TASK = 'Fastmedia Assistenza - controllo giornaliero'; $giroDir = Split-Path $segreto; $giroLog = "$giroDir\giro.log"
$fmCfg = "$env:windir\ServiceProfiles\LocalService\AppData\Roaming\FastmediaAssistenza\config"
$FM4_SHA = $pacchetti.marchio.sha256
# impronte di librustdesk.dll nelle release: fm3 su RustDesk 1.5.3, fm4 su 1.5.5 (come prove/comando.ps1)
$DLL_FM3 = "9bb6292f68970923c49b56d9c59d6fc078b13c0c76d42bca0c09f55ea3a22c9f"; $DLL_FM4 = "68f77a8355fe12abd54264f69a997408b52a20d6b30d5738f91353869794b583"
function Dll-Fm { $d = Join-Path (Split-Path $fm) "librustdesk.dll"; if (Test-Path $d) { (Get-FileHash $d -Algorithm SHA256).Hash.ToLower() } else { "" } }
function Segno { "$(Get-Content -Raw "$env:ProgramData\Fastmedia\programma-release.txt" -EA SilentlyContinue)".Trim() }
function Toml($file, $chiave) { $t = Get-Content -Raw "$fmCfg\$file" -EA SilentlyContinue; [regex]::Match("$t", "(?m)^\s*$chiave\s*=\s*'([^']*)'").Groups[1].Value }
# accesso diretto: la password permanente (cifrata) e il modo di verifica nella configurazione del servizio
function Accesso-Fm { "$(Toml 'FastmediaAssistenza.toml' 'password')|$(Toml 'FastmediaAssistenza2.toml' 'verification-method')|$(Toml 'FastmediaAssistenza2.toml' 'approve-mode')" }
function Server-Fm { "$(Toml 'FastmediaAssistenza2.toml' 'custom-rendezvous-server')|$(Toml 'FastmediaAssistenza2.toml' 'api-server')|$(Chiave FastmediaAssistenza)" }
function Orma-Fm { $i = Get-Item $fm -EA SilentlyContinue; if ($i) { "$($i.LastWriteTimeUtc.Ticks)/$($i.Length)" } else { "" } }
function Ver-Fm { "$((Get-Item $fm -EA SilentlyContinue).VersionInfo.ProductVersion)" }
function Scaricati { @(Get-Content scaricati.txt -EA SilentlyContinue | Where-Object { $_ -like '/rel/*' }) }
function Aspetta-Giro {
  for ($i = 0; $i -lt 400; $i++) { if ((Get-ScheduledTask -TaskName $TASK -EA SilentlyContinue).State -ne 'Running') { break }; Start-Sleep 3 }
}
function Lancia-Giro {
  # lancia l'attivita' come farebbe Windows ogni giorno (SYSTEM) e aspetta che finisca; mostra le righe nuove del registro
  Aspetta-Giro
  $righe = @(Get-Content $giroLog -EA SilentlyContinue).Count; $t0 = Get-Date
  Start-ScheduledTask -TaskName $TASK; Start-Sleep 5
  Aspetta-Giro
  $ti = Get-ScheduledTaskInfo -TaskName $TASK
  Write-Host "  giro: risultato $($ti.LastTaskResult), $([int]((Get-Date) - $t0).TotalSeconds) secondi"
  @(Get-Content $giroLog -EA SilentlyContinue | Select-Object -Skip $righe) | ForEach-Object { Write-Host "  giro.log | $_" }
}
function Esiti-Giro { @(Ricevuti giro | Where-Object { $_.esito }) }
function Risposta-Giro($marchio) { $x = $si.Clone(); $x["giro"] = @{ ok = $true; marchio = $marchio }; Risposte $x }
function Senza-Resti { -not @(Get-ChildItem "$giroDir\aggiornamento" -Filter '*.exe' -EA SilentlyContinue).Count }
# --- 3.0.12 (lavoro 110 della console): PC di un tecnico, con la console come «Server API» ----------------------------------------
function Opz($e, $o) { ((& $e --option $o | Out-String) -split "`n" | ForEach-Object { $_.Trim() } | Where-Object { $_ } | Select-Object -Last 1) }
function Cfg($h, $k, $api) { $j = '{"host":"' + $h + '","relay":"' + $h + '","api":"' + $api + '","key":"' + $k + '"}'; $b = [Convert]::ToBase64String([Text.Encoding]::ASCII.GetBytes($j)).Replace('+', '-').Replace('/', '_').ToCharArray(); [array]::Reverse($b); -join $b }
function Server-Di($e) { "$(Opz $e 'custom-rendezvous-server')|$(Opz $e 'api-server')|$(Opz $e 'key')" }
function Metti($e, $c) { & $e --config $c | Out-Null; Start-Sleep 5; Remove-Item "$env:ProgramData\Fastmedia\configurazione-sede.txt" -Force -EA SilentlyContinue }
function Prova-Tecnico($e, $pacchettoTecnici, $pacchettoCliente, $svc) {
  # 1. il PC di un tecnico come lo prepara la pagina «Programma per i tecnici» su Windows: server Fastmedia dell'MSI, console come Server API
  $t = File-Msi $pacchettoTecnici "Fastmedia-Tecnici.msi"
  Esito "PC del tecnico preparato col pacchetto dei tecnici" ((Msi "/i `"$t`"") -eq 0 -and (Opz $e 'api-server') -eq $n.fmConsole -and (Servizio $svc) -eq "Running") (Server-Di $e)
  $id = Id $e
  # 2. il file della pagina download del server Fastmedia (nome corto col codice): resta la console
  $f = File-Msi $pacchettoCliente "Fastmedia-Assistenza-licensed-$($n.codiceA).msi"
  Esito "MSI del server Fastmedia sul PC del tecnico: uscita 0" ((Msi "/i `"$f`"") -eq 0)
  $r = @(Ricevuti registra)
  Esito "Server API: resta la console" ((Opz $e 'api-server') -eq $n.fmConsole) (Server-Di $e)
  Esito "server e chiave del server Fastmedia" ((Opz $e 'custom-rendezvous-server') -eq $n.fmHost -and (Opz $e 'key') -eq $n.fmChiave) (Server-Di $e)
  Esito "registrato con lo stesso ID e una password di 20 caratteri" ($r.Count -eq 1 -and $r[0].id -eq $id -and $r[0].password.Length -eq 20) "$($r.Count) $id"
  Esito "nel registro: «E' il PC di un tecnico»" (Select-String -Path $log -SimpleMatch "E' il PC di un tecnico: la rubrica e l'accesso alla console restano." -Quiet)
  # 3. nome vecchio della console (porta 8443 dello stesso server) e file col nome lungo del server Fastmedia (sede A, interna)
  Risposte ($si + @{ } | ForEach-Object { $x = $_.Clone(); $x["msi-server"] = @{ nostre = @($n.fmChiave, $n.chiaveA); tolte = @() }; $x })
  Metti $e (Cfg $n.fmHost $n.fmChiave "https://sede-a.prova.invalid:8443")
  Esito "preparazione: Server API = nome vecchio della console" ((Opz $e 'api-server') -eq "https://sede-a.prova.invalid:8443") (Server-Di $e)
  $g = File-Msi $pacchettoCliente "Fastmedia-Assistenza-Sede-A-licensed-$($n.interna).msi"
  Esito "nome lungo del server Fastmedia, Server API col nome vecchio: resta la console (quella di oggi)" ((Msi "/i `"$g`"") -eq 0 -and (Opz $e 'api-server') -eq $n.fmConsole -and (Opz $e 'key') -eq $n.chiaveA -and (Opz $e 'custom-rendezvous-server') -eq "sede-a.prova.invalid") (Server-Di $e)
  # 4. PC col server come Server API (cliente): come prima, il server
  Metti $e (Cfg "sede-a.prova.invalid" $n.chiaveA "https://sede-a.prova.invalid")
  Esito "PC di un cliente (Server API = il server): resta il server" ((Msi "/i `"$g`"") -eq 0 -and (Opz $e 'api-server') -eq "https://sede-a.prova.invalid" -and (Opz $e 'key') -eq $n.chiaveA) (Server-Di $e)
  # 5. Server API di un'altra console (non la nostra): il server, come prima
  Metti $e (Cfg "sede-a.prova.invalid" $n.chiaveA "https://console.altra.prova.invalid")
  Esito "Server API di un'altra console: messo il server" ((Msi "/i `"$g`"") -eq 0 -and (Opz $e 'api-server') -eq "https://sede-a.prova.invalid") (Server-Di $e)
  # 6. server dedicato (sede B) sul PC del tecnico: il PC si sposta come sempre (Decisioni 55-61), Server API compreso
  Metti $e (Cfg "sede-a.prova.invalid" $n.chiaveA $n.fmConsole)
  Esito "preparazione: di nuovo la console" ((Opz $e 'api-server') -eq $n.fmConsole) (Server-Di $e)
  $b = File-Msi $pacchettoCliente "Fastmedia-Assistenza-Sede-B-licensed-$($n.dedicata).msi"
  Esito "server dedicato sul PC del tecnico: spostato, Server API del server dedicato" ((Msi "/i `"$b`"") -eq 0 -and (Opz $e 'key') -eq $n.chiaveB -and (Opz $e 'api-server') -eq "https://sede-b.prova.invalid") (Server-Di $e)
  Esito "stesso ID dall'inizio alla fine" ((Id $e) -eq $id) "$id $(Id $e)"
  Esito "un programma solo acceso" (($svc -eq "RustDesk" -and -not (Test-Path $fm)) -or ($svc -eq "FastmediaAssistenza" -and ((Servizio RustDesk) -ne "Running"))) "$(Stato-Rd) | $(Stato-Fm)"
}
switch ($env:CASO) {
"nuovo" {
  # il primo scaricamento, rinominato dal browser perche' ce n'era gia' uno
  $f = File-Msi "Fastmedia-Assistenza.msi" "$a (1).msi"
  Esito "installazione: uscita 0" ((Msi "/i `"$f`"") -eq 0)
  $id = Id $rd; $r = @(Ricevuti registra)
  Esito "RustDesk installato e servizio acceso" ((Servizio RustDesk) -eq "Running")
  Esito "collegato alla sede A" ((Chiave RustDesk) -eq $n.chiaveA) (Chiave RustDesk)
  Esito "Decisione 56: chiesto alla console prima di installare" (@(Ricevuti controlla).Count -eq 1 -and (Ricevuti controlla)[0].code -eq $n.codiceA)
  Esito "registrato con ID e password di 20 caratteri" ($r.Count -eq 1 -and $r[0].id -eq $id -and $r[0].password.Length -eq 20 -and $r[0].code -eq $n.codiceA) "$($r.Count) $id"
  Write-Host ($r[0].info | ConvertTo-Json)
  Esito "dati del PC raccolti" ($r[0].info.sistema -and $r[0].info.cpu -and $r[0].info.ram -match '^[0-9.]+ GB$' -and $r[0].info.ip -and $r[0].info.versione -match 'build')
  Esito "segreto del PC salvato" ((Get-Content -Raw $segreto) -eq "segretofintodiprova12345")
  Esito "3.0.11: risposta normale: «Accesso diretto attivo» come prima, niente attesa" ((Select-String -Path $log -SimpleMatch "Accesso diretto attivo: i tecnici Fastmedia entrano dalla loro rubrica" -Quiet) -and -not (Select-String -Path $log -SimpleMatch "in attesa di conferma" -Quiet))
  Esito "un solo collegamento «Assistenza Fastmedia» sul desktop e uno nel menu, aprono RustDesk" (Uno-Solo $rd) (Testo-Collegamenti)
  Esito "collegamento a Fastmedia Hub" ((Get-Content -Raw "$menu\Fastmedia Hub.url") -match 'URL=https://hub.fastmedia.it/')
  Esito "3.0.7: file dell'MSI in «Fastmedia Installazione», niente «Fastmedia Assistenza»" ((Test-Path "$cartella\FastmediaInstalla.exe") -and (Test-Path "$cartella\fastmedia.ico") -and -not (Test-Path $vecchia)) (@(Get-ChildItem $env:ProgramFiles -Filter 'Fastmedia*' | % Name) -join ', ')
  Esito "3.0.7: icone dei collegamenti e di Fastmedia Hub nella cartella nuova" (Icone-In $cartella) (@(Icone) -join ' | ')
  Esito "3.0.7: la cartella dell'MSI non la tiene in uso nessuno (programmi lanciati da System32)" (Cartella-Libera)
  # una cartella «Fastmedia Assistenza» con dentro qualcosa non si tocca mai; vuota si toglie (riparazione piu' sotto)
  New-Item -ItemType Directory -Force $vecchia | Out-Null; Set-Content "$vecchia\altro.txt" "di qualcun altro"
  Collegamenti-Vecchi; Metti-Altrui
  Esito "messi quelli di prima, per vedere se spariscono" (-not (Uno-Solo $rd))
  Esito "nessuno script e nessun PowerShell nell'MSI" (-not @(Get-ChildItem $cartella | Where-Object { $_.Extension -match 'ps1|cmd|bat|vbs' }).Count -and -not (Select-String -Path msi.log -Pattern 'powershell' -Quiet)) (@(Get-ChildItem $cartella | % Name) -join ', ')
  Esito "stesso file due volte: password nuova" ((Msi "/i `"$f`"") -eq 0 -and @(Ricevuti registra).Count -eq 2 -and (Ricevuti registra)[1].password -ne $r[0].password -and (Ricevuti registra)[1].segreto -eq "segretofintodiprova12345")
  Esito "i «RustDesk» che aprono un altro programma restano" (Altrui-Restano) (Testo-Collegamenti)
  Esito "aggiornando spariscono i collegamenti coi nomi di prima" (Uno-Solo $rd) (Testo-Collegamenti)
  Esito "3.0.7: cartella «Fastmedia Assistenza» con un file dentro: lasciata com'era" ((Test-Path "$vecchia\altro.txt") -and -not (Al-Riavvio $vecchia))
  Remove-Item "$vecchia\altro.txt" -Force
  Esito "riparazione da «App installate»: stessa sede, anche senza nome" ((Msi "/i $((Prodotti)[0].PSChildName) REINSTALL=ALL REINSTALLMODE=omus") -eq 0 -and @(Ricevuti registra).Count -eq 3 -and (Chiave RustDesk) -eq $n.chiaveA)
  Esito "3.0.7: cartella «Fastmedia Assistenza» vuota: tolta subito" (-not (Test-Path $vecchia) -and -not (Al-Riavvio $vecchia))
  # stesso MSI col nome di un'altra sede: passaggio al server dedicato del cliente
  Risposte ($si + @{ } | ForEach-Object { $x = $_.Clone(); $x["msi-server"] = @{ nostre = @($n.chiaveA); tolte = @() }; $x["registra"] = @{ ok = $true; giro = $true; giro_script = "# controllo finto`r`nexit 0" }; $x })
  $g = File-Msi "Fastmedia-Assistenza.msi" "Fastmedia-Assistenza-Sede-B-licensed-$($n.dedicata).msi"
  Esito "stesso MSI, nome della sede B: PC spostato (server nostro)" ((Msi "/i `"$g`"") -eq 0 -and (Chiave RustDesk) -eq $n.chiaveB) (Chiave RustDesk)
  Esito "stesso ID dopo il passaggio" ((Id $rd) -eq $id)
  Esito "una voce sola in App installate" (@(Prodotti).Count -eq 1) @(Prodotti).Count
  Esito "controllo giornaliero acceso per il cliente: attivita' creata" ([bool](Get-ScheduledTask -TaskName 'Fastmedia Assistenza - controllo giornaliero' -EA SilentlyContinue))
  Esito "disinstallazione: uscita 0" ((Msi "/x $((Prodotti)[0].PSChildName)") -eq 0)
  for ($i = 0; $i -lt 60 -and (Test-Path $rd); $i++) { Start-Sleep 2 }
  Esito "Decisione 52: RustDesk tolto (prima non c'era)" (-not (Test-Path $rd) -and -not (Servizio RustDesk))
  Esito "tolti collegamenti, attivita', cartella e sede ricordata" (-not (Testo-Collegamenti) -and -not (Test-Path "$menu\Fastmedia Hub.url") -and (Nessuna-Cartella) -and -not (Get-ScheduledTask -TaskName 'Fastmedia Assistenza - controllo giornaliero' -EA SilentlyContinue) -and -not (Get-ItemProperty HKLM:\SOFTWARE\Fastmedia\Assistenza -Name Sede -EA SilentlyContinue))
}
"attesa" {
  # 3.0.11 (lavoro 101 della console, Decisione 107): la console risponde che il PC (pagina download) aspetta la conferma di un
  # tecnico. Il PC aveva gia' il controllo giornaliero (tornato in attesa dopo «Sblocca»): si toglie come prima, col motivo giusto
  $ATT = "Accesso diretto in attesa di conferma di un tecnico Fastmedia: fino ad allora per entrare serve la password che legge chi e' davanti al PC"
  $ATT_GIRO = "Il controllo giornaliero del PC (se Fastmedia lo usa per il tuo cliente) arriva riaprendo l'MSI dopo la conferma"
  $TOLTO = "Controllo giornaliero del PC tolto: il PC e' in attesa di conferma di un tecnico Fastmedia"
  New-Item -ItemType Directory -Force $giroDir | Out-Null; Set-Content "$giroDir\giro.ps1" "# controllo finto`r`nexit 0"
  $x = New-ScheduledTaskAction -Execute powershell.exe -Argument "-NoProfile -Command exit"
  Register-ScheduledTask -TaskName $TASK -Action $x -User SYSTEM -RunLevel Highest -Force | Out-Null
  Risposte ($si + @{ } | ForEach-Object { $y = $_.Clone(); $y["registra"] = @{ ok = $true; attesa = $true; giro = $false; segreto = "segretofintodiprova12345"; messaggio = "Programma installato. L'accesso diretto e' in attesa di conferma di un tecnico Fastmedia." }; $y })
  $f = File-Msi "Fastmedia-Assistenza.msi" "$a.msi"
  $prima = @(Get-Content $log -EA SilentlyContinue).Count
  Esito "attesa: installazione, uscita 0" ((Msi "/i `"$f`"") -eq 0)
  $nuove = @(Get-Content $log -EA SilentlyContinue | Select-Object -Skip $prima)
  function Riga($t) { [bool]@($nuove | Where-Object { $_ -match ('\[msi\] ' + [regex]::Escape($t) + '$') }).Count }
  Esito "attesa: registrato (ID e password di 20 caratteri)" (@(Ricevuti registra).Count -eq 1 -and (Ricevuti registra)[0].id -eq (Id $rd) -and (Ricevuti registra)[0].password.Length -eq 20)
  Esito "attesa: messaggio «in attesa di conferma di un tecnico Fastmedia»" (Riga $ATT) ($nuove -join ' / ')
  Esito "attesa: riga sul controllo giornaliero (arriva riaprendo l'MSI dopo la conferma)" (Riga $ATT_GIRO)
  Esito "attesa: niente «Accesso diretto attivo»" (-not @($nuove | Where-Object { $_ -match 'Accesso diretto attivo' }).Count)
  Esito "attesa: controllo giornaliero di prima tolto, col motivo dell'attesa" ((Riga $TOLTO) -and -not (Test-Path "$giroDir\giro.ps1") -and -not (Get-ScheduledTask -TaskName $TASK -EA SilentlyContinue)) (Giro-Info)
  Esito "attesa: niente «spento per questo cliente»" (-not @($nuove | Where-Object { $_ -match 'spento per questo cliente' }).Count)
  Esito "attesa: segreto salvato (serve dopo la conferma)" ((Get-Content -Raw $segreto) -eq "segretofintodiprova12345")
  Esito "attesa: RustDesk acceso e collegato alla sede A" ((Servizio RustDesk) -eq "Running" -and (Chiave RustDesk) -eq $n.chiaveA)
  # il tecnico conferma; l'MSI riaperto riceve la risposta di sempre: come la 3.0.10
  Risposte $si
  $prima = @(Get-Content $log -EA SilentlyContinue).Count
  Esito "dopo la conferma: MSI riaperto, uscita 0" ((Msi "/i `"$f`"") -eq 0)
  $nuove = @(Get-Content $log -EA SilentlyContinue | Select-Object -Skip $prima)
  Esito "dopo la conferma: registrato col segreto avuto in attesa" (@(Ricevuti registra).Count -eq 2 -and (Ricevuti registra)[1].segreto -eq "segretofintodiprova12345")
  Esito "dopo la conferma: «Accesso diretto attivo», niente attesa" ((Riga "Accesso diretto attivo: i tecnici Fastmedia entrano dalla loro rubrica") -and -not @($nuove | Where-Object { $_ -match 'in attesa di conferma' }).Count) ($nuove -join ' / ')
  # controllo giornaliero spento per il cliente (non in attesa): testo di prima
  Set-Content "$giroDir\giro.ps1" "# controllo finto`r`nexit 0"
  $prima = @(Get-Content $log -EA SilentlyContinue).Count
  Esito "spento per il cliente: MSI riaperto, uscita 0" ((Msi "/i `"$f`"") -eq 0)
  $nuove = @(Get-Content $log -EA SilentlyContinue | Select-Object -Skip $prima)
  Esito "spento per il cliente: «tolto (spento per questo cliente)» come prima" ((Riga "Controllo giornaliero del PC tolto (spento per questo cliente)") -and -not (Test-Path "$giroDir\giro.ps1")) ($nuove -join ' / ')
}
"altro-server" {
  $id = RustDesk-Di-Prima $n.chiaveX; Esito "RustDesk di un altro server" ((Chiave RustDesk) -eq $n.chiaveX) (Chiave RustDesk)
  $f = File-Msi "Fastmedia-Assistenza.msi" "$a.msi"
  Esito "Decisione 55: si ferma (1603)" ((Msi "/i `"$f`"") -eq 1603)
  Esito "PC com'era, segnalato alla console, niente registrazione" ((Chiave RustDesk) -eq $n.chiaveX -and (Id $rd) -eq $id -and (Servizio RustDesk) -eq "Running" -and @(Ricevuti server-sconosciuto).Count -eq 1 -and @(Ricevuti registra).Count -eq 0 -and @(Prodotti).Count -eq 0)
  $es = @(Ricevuti esito)
  Esito "3.0.8: la console sa che ci si e' fermati (nome del PC e motivo, niente password)" ($es.Count -eq 1 -and $es[0].motivo -match 'altro server' -and $es[0].hostname -eq $env:COMPUTERNAME -and $es[0].da -eq 'msi' -and -not $es[0].password) ($es | ConvertTo-Json -Compress)
  Risposte @{ "msi-server" = @{ stato = 500 }; controlla = @{ stato = 500 } }
  Esito "console che non risponde: si ferma lo stesso, PC com'era" ((Msi "/i `"$f`"") -eq 1603 -and (Chiave RustDesk) -eq $n.chiaveX -and (Servizio RustDesk) -eq "Running")
  Risposte @{ "msi-server" = @{ nostre = @(); tolte = @($n.chiaveX) }; controlla = @{ ok = $true }; registra = @{ ok = $true; giro = $false } }
  Esito "Decisione 58: server nostro eliminato, il PC si sposta con lo stesso ID" ((Msi "/i `"$f`"") -eq 0 -and (Chiave RustDesk) -eq $n.chiaveA -and (Id $rd) -eq $id)
  Esito "Decisione 56 chiesta lo stesso" (@(Ricevuti controlla).Count -ge 1)
  Esito "disinstallazione: uscita 0" ((Msi "/x $((Prodotti)[0].PSChildName)") -eq 0); Start-Sleep 5
  Esito "Decisione 52: il RustDesk del cliente resta" ((Test-Path $rd) -and (Servizio RustDesk) -eq "Running")
  Esito "e riprende il suo collegamento, al posto del nostro" ((Testo-Collegamenti) -eq "desktop: rustdesk -> rustdesk.exe; menu: rustdesk -> rustdesk.exe") (Testo-Collegamenti)
  # di nuovo, con due «RustDesk» che aprono un altro programma: il nostro sparisce, quelli non si toccano
  Esito "installato di nuovo" ((Msi "/i `"$f`"") -eq 0 -and (Uno-Solo $rd)) (Testo-Collegamenti)
  Metti-Altrui
  Esito "disinstallato di nuovo: uscita 0" ((Msi "/x $((Prodotti)[0].PSChildName)") -eq 0); Start-Sleep 5
  Esito "i «RustDesk» che aprono un altro programma restano anche disinstallando, e non si riscrivono" (Altrui-Restano) (Testo-Collegamenti)
  Esito "nel menu Start torna il RustDesk del cliente, il nostro non c'e' piu'" ((Testo-Collegamenti) -eq "menu: rustdesk -> rustdesk.exe") (Testo-Collegamenti)
}
"ferma" {
  Risposte @{ controlla = @{ ok = $true; ferma = "Questo PC risulta di un cliente con un server dedicato" } }
  $f = File-Msi "Fastmedia-Assistenza.msi" "$a.msi"
  Esito "Decisione 56: cliente con server dedicato, si ferma" ((Msi "/i `"$f`"") -eq 1603)
  Esito "niente installato" (-not (Test-Path $rd) -and -not (Test-Path $cartella) -and @(Prodotti).Count -eq 0)
  Stop-Process -Id $console.Id -Force
  Esito "sede Fastmedia, console spenta: non installa" ((Msi "/i `"$f`"") -eq 1603 -and -not (Test-Path $rd))
  $g = File-Msi "Fastmedia-Assistenza.msi" "Fastmedia-Assistenza-Sede-B-licensed-$($n.dedicata).msi"
  Esito "server dedicato, console spenta: installa e collega, come prima" ((Msi "/i `"$g`"") -eq 0 -and (Chiave RustDesk) -eq $n.chiaveB)
}
"nomi" {
  # 3.0.6: «Fastmedia-Assistenza.msi» senza niente non si ferma piu' (server Fastmedia dell'MSI, caso corto-cliente)
  foreach ($x in @("$a-rotto.msi", "Fastmedia-Assistenza-licensed-.msi", "Fastmedia-Assistenza-licensed-$($n.codiceA.Substring(1)).msi", "Fastmedia-Assistenza-licensed-$($n.codiceA)x.msi")) { $f = File-Msi "Fastmedia-Assistenza.msi" $x; Esito "nome senza sede o rovinato ($($x.Length)): si ferma" ((Msi "/i `"$f`"") -eq 1603 -and -not (Test-Path $rd)) }
  Esito "nel nostro registro non c'e' il testo della sede" ((Select-String -Path $log -Pattern 'nome del file' -Quiet) -and -not (Select-String -Path $log -SimpleMatch $n.interna.Substring(0, 30) -Quiet))
  Esito "errore che spiega dove guardare" (Select-String -Path msi.log -Encoding Unicode -Pattern 'Installazione fermata' -Quiet)
  $exe = "$env:TEMP\FastmediaInstalla.exe"; Copy-Item msi/FastmediaInstalla.exe $exe
  foreach ($x in @("$a.msi", "$a(1).msi", "$a (12).msi", "$a-1.msi", "$a - Copia.msi", "copia di $a.msi")) {
    $p = Start-Process $exe "leggi-nome --msi `"C:\x\$x`" --scrivi `"$env:TEMP\nome.txt`"" -Wait -PassThru
    Esito "nome: $($x.Replace($n.interna, '...'))" ($p.ExitCode -eq 0 -and (Get-Content -Raw "$env:TEMP\nome.txt") -like "sede-a.prova.invalid|https://sede-a.prova.invalid|$($n.chiaveA)|$($n.codiceA)|True|$($n.configA)")
  }
  # 3.0.6: nome corto (solo il codice) = server Fastmedia dell'MSI, uguale campo per campo al nome lungo dello stesso server
  $corto = "$($n.fmHost)|$($n.fmApi)|$($n.fmChiave)|$($n.codiceA)|True|$($n.fmConfig)"
  foreach ($x in @("Fastmedia-Assistenza-licensed-$($n.codiceA).msi", "Fastmedia-Assistenza-licensed-$($n.codiceA) (1).msi", "Fastmedia-Assistenza-licensed-$($n.codiceA)-1.msi", "Fastmedia-Assistenza-licensed-$($n.codiceA) - Copia.msi", "Fastmedia-Assistenza-Fm-licensed-$($n.fmLunga).msi")) {
    $p = Start-Process $exe "leggi-nome --msi `"C:\x\$x`" --scrivi `"$env:TEMP\nome.txt`"" -Wait -PassThru
    $letto = Get-Content -Raw "$env:TEMP\nome.txt"; Esito "nome corto: $($x.Replace($n.codiceA, '<codice>').Replace($n.fmLunga, '<lungo>'))" ($p.ExitCode -eq 0 -and $letto -ceq $corto) "$letto"
  }
  foreach ($x in @("Fastmedia-Assistenza-licensed-$($n.codiceA.Substring(0, 23)).msi", "Fastmedia-Assistenza-licensed-$($n.codiceA)AB.msi", "Fastmedia-Assistenza-licensed-x.msi")) {
    $p = Start-Process $exe "leggi-nome --msi `"C:\x\$x`" --scrivi `"$env:TEMP\nome.txt`"" -Wait -PassThru
    Esito "nome corto rovinato: non valido ($($x.Length))" ($p.ExitCode -eq 1 -and (Get-Content -Raw "$env:TEMP\nome.txt") -eq "non valido")
  }
  $forme = @(python prove/nomi-msi.py forme); Esito "forme da provare" ($forme.Count -eq 9) $forme.Count
  foreach ($r in $forme) {
    $testo, $atteso = $r -split ' ', 2
    $p = Start-Process $exe "leggi-nome --msi `"C:\x\Fastmedia-Assistenza-S-licensed-$testo (1).msi`" --scrivi `"$env:TEMP\nome.txt`"" -Wait -PassThru
    $letto = Get-Content -Raw "$env:TEMP\nome.txt"; Esito "forma: $(($atteso -split '\|')[0,1,3,4] -join ' ')" ($p.ExitCode -eq 0 -and $letto -ceq $atteso) "$letto / $atteso"
  }
  $f = File-Msi "Fastmedia-Assistenza.msi" "qualsiasi.msi"
  Esito "winget (GENERICO=1): programma senza sede, niente console" ((Msi "/i `"$f`" GENERICO=1") -eq 0 -and (Servizio RustDesk) -eq "Running" -and -not (Chiave RustDesk) -and -not (Test-Path ricevuti.jsonl))
  Esito "poi la sede dalla riga di msiexec (Intune): FMSEDE" ((Msi "/i `"$f`" FMSEDE=$($n.interna)") -eq 0 -and (Chiave RustDesk) -eq $n.chiaveA -and @(Ricevuti registra).Count -eq 1)
}
"msi-vecchio" {
  $v = Join-Path $giu "vecchio.msi"; Copy-Item msi/vecchio.msi $v
  Esito "MSI vecchio (per sede) installato" ((Msi "/i `"$v`"") -eq 0 -and @(Prodotti).Count -eq 1)
  New-Item -ItemType Directory -Force "$env:ProgramData\Fastmedia" | Out-Null; Set-Content "$env:ProgramData\Fastmedia\rustdesk-da-msi.txt" "1.5.3"
  $id = RustDesk-Di-Prima $n.chiaveA
  $f = File-Msi "Fastmedia-Assistenza.msi" "$a-rotto.msi"   # 3.0.6: un nome senza sede non si ferma piu', uno rovinato si'
  Esito "MSI nuovo che si ferma: quello vecchio resta" ((Msi "/i `"$f`"") -eq 1603 -and @(Prodotti).Count -eq 1 -and (Prodotti)[0].DisplayVersion -eq "2.44.1" -and (Test-Path "$vecchia\installa.ps1") -and (Test-Path $rd)) (@(Prodotti | % DisplayVersion) -join ',')
  $f = File-Msi "Fastmedia-Assistenza.msi" "$a.msi"
  Esito "MSI nuovo sopra il vecchio: lo sostituisce, stesso ID" ((Msi "/i `"$f`"") -eq 0 -and @(Prodotti).Count -eq 1 -and (Prodotti)[0].DisplayVersion -eq (Get-Content -Raw msi/pacchetti.json | ConvertFrom-Json).versione -and (Id $rd) -eq $id -and -not (Test-Path "$vecchia\installa.ps1"))
  Esito "3.0.7: cartella del vecchio MSI tolta, file nella cartella nuova" (-not (Test-Path $vecchia) -and (Test-Path "$cartella\FastmediaInstalla.exe")) (@(Get-ChildItem $env:ProgramFiles -Filter 'Fastmedia*' | % Name) -join ', ')
  Esito "segno del vecchio MSI rispettato: disinstallando RustDesk si toglie" ((Msi "/x $((Prodotti)[0].PSChildName)") -eq 0)
  for ($i = 0; $i -lt 60 -and (Test-Path $rd); $i++) { Start-Sleep 2 }; Esito "RustDesk tolto" (-not (Test-Path $rd))
}
"marchio-passaggio" {
  $id = RustDesk-Di-Prima $n.chiaveA
  # profilo di un altro utente: li' SYSTEM non deve scrivere niente
  $altro = "$env:SystemDrive\Users\finto\AppData\Roaming"; New-Item -ItemType Directory -Force "$altro\RustDesk\config" | Out-Null
  Set-Content "$altro\RustDesk\config\RustDesk_prova.toml" "prova = 'x'"
  $f = File-Msi "Fastmedia-Assistenza-marchio.msi" "$a.msi"
  Esito "passaggio a FastmediaAssistenza: uscita 0" ((Msi "/i `"$f`"") -eq 0)
  Esito "stesso ID ($id)" ((Id $fm) -eq $id)
  Esito "nel profilo degli utenti SYSTEM non ha scritto niente" ((Test-Path "$altro\RustDesk\config\RustDesk_prova.toml") -and -not (Test-Path "$altro\FastmediaAssistenza")) (@(Get-ChildItem -Recurse "$altro\FastmediaAssistenza" -EA SilentlyContinue | % Name) -join ', ')
  Esito "3.0.9: RustDesk fermo e disattivato (non tolto), FastmediaAssistenza acceso e collegato" ((Fermo-Rd) -and (Servizio FastmediaAssistenza) -eq "Running" -and (Chiave FastmediaAssistenza) -eq $n.chiaveA) (Stato-Rd)
  Esito "3.0.9: segno del passaggio con data e ID" (Segno-Fermo $id) (Stato-Rd)
  $d1 = Get-Content -Raw $segnoFermo
  Esito "registrato con lo stesso ID" (@(Ricevuti registra).Count -eq 1 -and (Ricevuti registra)[0].id -eq $id)
  Esito "un solo collegamento, apre FastmediaAssistenza" (Uno-Solo $fm) (Testo-Collegamenti)
  $g = File-Msi "Fastmedia-Assistenza.msi" "$a (2).msi"
  Esito "3.0.9: di nuovo l'MSI col marchio: RustDesk resta fermo, data del segno uguale, registrato" ((Msi "/i `"$f`"") -eq 0 -and (Fermo-Rd) -and (Get-Content -Raw $segnoFermo) -eq $d1 -and (Id $fm) -eq $id -and @(Ricevuti registra).Count -eq 2) (Stato-Rd)
  Esito "poi l'MSI col RustDesk ufficiale: non lo riaccende accanto" ((Msi "/i `"$g`"") -eq 0 -and (Fermo-Rd) -and (Id $fm) -eq $id) (Stato-Rd)
  Esito "disinstallazione: resta (ha preso il posto del programma del cliente), col suo collegamento" ((Msi "/x $((Prodotti)[0].PSChildName)") -eq 0 -and (Test-Path $fm) -and (Uno-Solo $fm)) (Testo-Collegamenti)
}
"marchio-rdmsi" {
  # 3.0.4 (voce msi-unico-rustdesk-msi): RustDesk messo dal suo MSI ufficiale. Prima restava sul PC, fermo, dopo circa 3 minuti
  Invoke-WebRequest "https://github.com/rustdesk/rustdesk/releases/download/1.5.3/rustdesk-1.5.3-x86_64.msi" -OutFile "$env:TEMP\rd.msi" -UseBasicParsing
  $p = Start-Process msiexec.exe -ArgumentList "/i `"$env:TEMP\rd.msi`" /qn /norestart" -PassThru -Wait
  for ($i = 0; $i -lt 60 -and -not ((Test-Path $rd) -and (Servizio RustDesk) -eq "Running"); $i++) { Start-Sleep 2 }
  $j = '{"host":"altro.prova.invalid","relay":"","api":"","key":"' + $n.chiaveA + '"}'; $b = [Convert]::ToBase64String([Text.Encoding]::ASCII.GetBytes($j)).Replace('+', '-').Replace('/', '_').ToCharArray(); [array]::Reverse($b)
  & $rd --config (-join $b) | Out-Null; Start-Sleep 3; $id = Id $rd
  $rdMsi = { @(Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\*' -EA SilentlyContinue | Where-Object { $_.DisplayName -eq 'RustDesk' -and $_.WindowsInstaller -eq 1 }) }
  Esito "RustDesk installato col suo MSI (ID $id)" ($p.ExitCode -eq 0 -and $id.Length -ge 8 -and @(& $rdMsi).Count -eq 1) "$($p.ExitCode)"
  $f = File-Msi "Fastmedia-Assistenza-marchio.msi" "$a.msi"
  $t0 = Get-Date; $u = Msi "/i `"$f`""; $sec = [int]((Get-Date) - $t0).TotalSeconds
  Esito "passaggio a FastmediaAssistenza: uscita 0, in meno di 2 minuti ($sec s)" ($u -eq 0 -and $sec -lt 120) "$u, $sec s"
  Esito "stesso ID ($id), FastmediaAssistenza acceso e collegato" ((Id $fm) -eq $id -and (Servizio FastmediaAssistenza) -eq "Running" -and (Chiave FastmediaAssistenza) -eq $n.chiaveA)
  # 3.0.9 (lavoro 90): niente piu' attivita' «togli RustDesk»: RustDesk del suo MSI resta fermo, lo toglie il controllo giornaliero (msiexec /x)
  Start-Sleep 30
  Esito "3.0.9: RustDesk del suo MSI resta installato, fermo e disattivato, col segno" ((Fermo-Rd) -and @(& $rdMsi).Count -eq 1 -and (Segno-Fermo $id)) (Stato-Rd)
  Esito "3.0.9: nessuna attivita' «togli RustDesk»" (-not (Get-ScheduledTask -TaskName "Fastmedia Assistenza - togli RustDesk" -EA SilentlyContinue) -and -not (Test-Path "$env:ProgramData\Fastmedia\togli-rustdesk.cmd"))
  Esito "FastmediaAssistenza ancora acceso, stesso ID, un solo collegamento" ((Servizio FastmediaAssistenza) -eq "Running" -and (Id $fm) -eq $id -and (Uno-Solo $fm)) (Testo-Collegamenti)
  Esito "registrato con lo stesso ID" (@(Ricevuti registra).Count -eq 1 -and (Ricevuti registra)[0].id -eq $id)
}
"marchio-antivirus" {
  # 3.0.9 (lavoro 90, Decisione 99): l'antivirus toglie FastmediaAssistenza appena installato -> RustDesk ufficiale riacceso con il
  # suo ID, collegato alla sede, password e registrazione; la console lo sa (riga con la regola Kaspersky)
  $id = RustDesk-Di-Prima $n.chiaveA
  $av = Antivirus "subito"
  $f = File-Msi "Fastmedia-Assistenza-marchio.msi" "$a.msi"
  $u = Msi "/i `"$f`""; Start-Sleep 5; Stop-Job $av; Get-Content antivirus.txt -EA SilentlyContinue | ForEach-Object { Write-Host "  antivirus: $_" }
  Esito "il finto antivirus ha tolto FastmediaAssistenza.exe" ((Get-Content antivirus.txt -EA SilentlyContinue) -match '^tolto')
  Esito "uscita 0 (c'e' RustDesk ufficiale)" ($u -eq 0) $u
  Esito "RustDesk ufficiale acceso (automatico), stesso ID, collegato alla sede, col vassoio, senza segno" ((Servizio RustDesk) -eq "Running" -and "$((Get-Service RustDesk).StartType)" -eq "Automatic" -and (Id $rd) -eq $id -and (Chiave RustDesk) -eq $n.chiaveA -and (Test-Path $vassoio) -and -not (Test-Path $segnoFermo)) (Stato-Rd)
  $r = @(Ricevuti registra); $e = @(Ricevuti esito)
  Esito "registrato una volta, con RustDesk, lo stesso ID e una password di 20 caratteri" ($r.Count -eq 1 -and $r[0].id -eq $id -and $r[0].programma -eq 'RustDesk' -and $r[0].password.Length -eq 20) ($r | ConvertTo-Json -Compress -Depth 2).Substring(0, 200)
  Esito "alla console una riga «da msi» con la regola Kaspersky" ($e.Count -eq 1 -and $e[0].da -eq 'msi' -and $e[0].motivo -match 'RustDesk ufficiale' -and $e[0].motivo -match 'kaspersky' -and $e[0].code -eq $n.codiceA) ($e | ConvertTo-Json -Compress)
  Esito "resti di FastmediaAssistenza tolti (servizio, cartella, voce in App installate, segno della release)" (-not (Get-Service FastmediaAssistenza -EA SilentlyContinue) -and -not (Test-Path (Split-Path $fm)) -and -not (Test-Path 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\FastmediaAssistenza') -and -not (Segno))
  Esito "un solo collegamento, apre RustDesk" (Uno-Solo $rd) (Testo-Collegamenti)
  # riaperto con l'antivirus ancora attivo: di nuovo RustDesk acceso e registrato
  $av = Antivirus "subito"; $u = Msi "/i `"$f`""; Start-Sleep 5; Stop-Job $av
  Esito "riaperto con l'antivirus: uscita 0, RustDesk acceso, stesso ID, seconda registrazione" ($u -eq 0 -and (Servizio RustDesk) -eq "Running" -and (Id $rd) -eq $id -and @(Ricevuti registra).Count -eq 2 -and (Ricevuti registra)[1].programma -eq 'RustDesk') (Stato-Rd)
}
"marchio-antivirus-password" {
  # come sul PC del 17/12/2026: l'antivirus toglie il programma quando gli si imposta la password -> RustDesk prima di fermarlo per sempre
  $id = RustDesk-Di-Prima $n.chiaveA
  $av = Antivirus "password"
  $f = File-Msi "Fastmedia-Assistenza-marchio.msi" "$a.msi"
  $u = Msi "/i `"$f`""; Start-Sleep 5; Stop-Job $av; Get-Content antivirus.txt -EA SilentlyContinue | ForEach-Object { Write-Host "  antivirus: $_" }
  Esito "il finto antivirus ha tolto FastmediaAssistenza.exe alla password" ((Get-Content antivirus.txt -EA SilentlyContinue) -match '^tolto password')
  Esito "uscita 0, RustDesk ufficiale acceso, stesso ID, collegato alla sede" ($u -eq 0 -and (Servizio RustDesk) -eq "Running" -and "$((Get-Service RustDesk).StartType)" -eq "Automatic" -and (Id $rd) -eq $id -and (Chiave RustDesk) -eq $n.chiaveA) (Stato-Rd)
  $r = @(Ricevuti registra); $e = @(Ricevuti esito)
  Esito "registrato solo con RustDesk (password di 20 caratteri)" ($r.Count -eq 1 -and $r[0].programma -eq 'RustDesk' -and $r[0].id -eq $id -and $r[0].password.Length -eq 20) "$($r.Count) $($r | % programma)"
  Esito "alla console una riga «da msi» col motivo della password" ($e.Count -eq 1 -and $e[0].motivo -match 'kaspersky' -and $e[0].motivo -match 'password') ($e | ConvertTo-Json -Compress)
  Esito "un solo collegamento, apre RustDesk" (Uno-Solo $rd) (Testo-Collegamenti)
}
"marchio-vuoto-antivirus" {
  # PC senza niente e antivirus: nel pacchetto col marchio non c'e' RustDesk ufficiale da mettere al suo posto. Si ferma (1603) e
  # la console lo sa (Domanda del lavoro 90: oggi il PC resta senza programma, si usa il comando che installa RustDesk)
  $av = Antivirus "subito"
  $f = File-Msi "Fastmedia-Assistenza-marchio.msi" "$a.msi"
  $u = Msi "/i `"$f`""; Start-Sleep 5; Stop-Job $av
  $e = @(Ricevuti esito)
  Esito "PC vuoto con l'antivirus: si ferma (1603) e la console lo sa" ($u -eq 1603 -and $e.Count -eq 1 -and $e[0].da -eq 'msi') "$u $($e | ConvertTo-Json -Compress)"
  Esito "nessun programma acceso (situazione da coprire col comando: Domanda del lavoro 90)" (-not (Test-Path $rd) -and (Servizio FastmediaAssistenza) -ne "Running") "$(Servizio FastmediaAssistenza)"
}
"marchio-id-diverso" {
  # 3.0.4 (voce msi-unico-id-presto): RustDesk con un ID che non e' quello della scheda di rete. La 3.0.3 si fermava al primo lancio 2 volte su 3
  $id0 = RustDesk-Di-Prima $n.chiaveA
  $nuovo = "$(Get-Random -Minimum 600000000 -Maximum 999999999)"
  Stop-Service RustDesk -Force; Get-Process rustdesk -EA SilentlyContinue | Stop-Process -Force -EA SilentlyContinue; Start-Sleep 2
  $t = "$env:windir\ServiceProfiles\LocalService\AppData\Roaming\RustDesk\config\RustDesk.toml"
  $righe = @(Get-Content $t | Where-Object { $_ -notmatch '^\s*(id|enc_id)\s*=' }); [IO.File]::WriteAllLines($t, [string[]](@("id = '$nuovo'") + $righe))
  Start-Service RustDesk; Start-Sleep 15; $id = Id $rd
  Esito "RustDesk con un ID diverso da quello della scheda di rete ($id0 -> $id)" ($id -eq $nuovo) "$nuovo, $id"
  $f = File-Msi "Fastmedia-Assistenza-marchio.msi" "$a.msi"
  Esito "al primo lancio: uscita 0" ((Msi "/i `"$f`"") -eq 0)
  Esito "stesso ID ($id), RustDesk fermo e disattivato, FastmediaAssistenza acceso" ((Id $fm) -eq $id -and (Fermo-Rd) -and (Servizio FastmediaAssistenza) -eq "Running") (Stato-Rd)
  Esito "registrato con lo stesso ID" (@(Ricevuti registra).Count -eq 1 -and (Ricevuti registra)[0].id -eq $id)
}
"marchio-profili" {
  # 3.0.4 (voce msi-unico-lettura-profili): senza la configurazione del servizio il server si legge dal profilo di un utente, ma solo
  # se il file e' davvero di quell'utente
  $null = RustDesk-Di-Prima ""
  Stop-Service RustDesk -Force; Set-Service RustDesk -StartupType Disabled; Get-Process rustdesk -EA SilentlyContinue | Stop-Process -Force -EA SilentlyContinue; Start-Sleep 2
  Remove-Item "$env:windir\ServiceProfiles\LocalService\AppData\Roaming\RustDesk\config\RustDesk2.toml" -Force -EA SilentlyContinue
  Remove-Item "$env:APPDATA\RustDesk\config\RustDesk2.toml" -Force -EA SilentlyContinue
  $pw = ConvertTo-SecureString ("Pv1!" + [guid]::NewGuid().ToString("N").Substring(0, 16)) -AsPlainText -Force
  New-LocalUser normale -Password $pw | Out-Null; Add-LocalGroupMember -SID S-1-5-32-545 -Member normale -EA SilentlyContinue
  $sid = (Get-LocalUser normale).SID.Value
  Start-Process cmd.exe -ArgumentList "/c exit" -Credential (New-Object Management.Automation.PSCredential("$env:COMPUTERNAME\normale", $pw)) -WorkingDirectory C:\ -LoadUserProfile -Wait
  $pr = (Get-ItemProperty "HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\ProfileList\$sid").ProfileImagePath
  $t = "$pr\AppData\Roaming\RustDesk\config\RustDesk2.toml"; New-Item -ItemType Directory -Force (Split-Path $t) | Out-Null
  [IO.File]::WriteAllText($t, "rendezvous_server = ''`n[options]`nkey = 'CHIAVEDIALTRI='`ncustom-rendezvous-server = 'altro.prova.invalid'`n")
  $f = File-Msi "Fastmedia-Assistenza-marchio.msi" "$a.msi"
  icacls $t /setowner "*$sid" | Out-Null
  $prima = @(Get-Content $log -EA SilentlyContinue).Count; $u = Msi "/i `"$f`""
  $righe = @(Get-Content $log -EA SilentlyContinue | Select-Object -Skip $prima) -join "`n"
  Esito "file dell'utente del profilo (non amministratore): si legge, PC su un altro server, si ferma (1603)" ($u -eq 1603 -and $righe -match "altro server RustDesk \(altro\.prova\.invalid\)" -and -not (Test-Path $fm)) "$u"
  icacls $t /setowner "*S-1-5-32-544" | Out-Null
  Remove-Item ricevuti.jsonl -EA SilentlyContinue   # il caso di prima segnala giustamente il server: qui contano solo le chiamate nuove
  $prima = @(Get-Content $log -EA SilentlyContinue).Count; $u = Msi "/i `"$f`""
  $righe = @(Get-Content $log -EA SilentlyContinue | Select-Object -Skip $prima) -join "`n"
  # 3.0.5 (Decisione 86): come il comando del lavoro 72, nel dubbio si ferma, senza mandare la chiave alla console
  Esito "stesso file ma degli amministratori (l'utente non lo e'): nel dubbio si ferma (1603), niente installato" ($u -eq 1603 -and $righe -match "nel dubbio non sposto il PC" -and -not (Test-Path $fm)) "$u $($righe.Substring(0, [Math]::Min(300, $righe.Length)))"
  Esito "la chiave del file dubbio non va alla console" (-not @(Ricevuti "server-sconosciuto").Count -and -not @(Ricevuti "msi-server" | Where-Object { "$($_ | ConvertTo-Json -Depth 5)" -match 'CHIAVEDIALTRI' }).Count)
  icacls $t /setowner "*$sid" | Out-Null; Remove-Item $t -Force
  $prima = @(Get-Content $log -EA SilentlyContinue).Count; $null = Msi "/i `"$f`""
  $righe = @(Get-Content $log -EA SilentlyContinue | Select-Object -Skip $prima) -join "`n"
  Esito "senza file nel profilo: nessun dubbio e nessun «altro server»" ($righe -notmatch "nel dubbio non sposto|altro server RustDesk") ($righe.Substring(0, [Math]::Min(300, $righe.Length)))
}
"marchio-nuovo" {
  $f = File-Msi "Fastmedia-Assistenza-marchio.msi" "$a.msi"
  Esito "PC vuoto: FastmediaAssistenza installato e collegato" ((Msi "/i `"$f`"") -eq 0 -and (Servizio FastmediaAssistenza) -eq "Running" -and (Chiave FastmediaAssistenza) -eq $n.chiaveA -and -not (Test-Path $rd))
  Esito "un solo collegamento, apre FastmediaAssistenza" (Uno-Solo $fm) (Testo-Collegamenti)
  Esito "disinstallazione: tolto, nessun collegamento" ((Msi "/x $((Prodotti)[0].PSChildName)") -eq 0 -and -not (Test-Path $fm) -and -not (Testo-Collegamenti)) (Testo-Collegamenti)
}
"interruttore" {
  # in console si accende «Passa a FastmediaAssistenza»: MSI ufficiale gia' sul PC, poi quello col marchio (stessa versione)
  $f = File-Msi "Fastmedia-Assistenza.msi" "$a.msi"; Esito "MSI ufficiale: uscita 0" ((Msi "/i `"$f`"") -eq 0); $id = Id $rd
  $g = File-Msi "Fastmedia-Assistenza-marchio.msi" "$a (1).msi"
  Esito "MSI col marchio sopra quello ufficiale: passa, stesso ID, RustDesk fermo, una voce sola" ((Msi "/i `"$g`"") -eq 0 -and (Id $fm) -eq $id -and (Fermo-Rd) -and @(Prodotti).Count -eq 1) (Stato-Rd)
  Esito "servizio acceso e collegato" ((Servizio FastmediaAssistenza) -eq "Running" -and (Chiave FastmediaAssistenza) -eq $n.chiaveA)
  Esito "passando da un MSI all'altro il collegamento resta uno" (Uno-Solo $fm) (Testo-Collegamenti)
}
"marchio-errore" {
  # l'installazione di FastmediaAssistenza non riesce (cartella occupata da un file): RustDesk deve tornare com'era
  $id = RustDesk-Di-Prima $n.chiaveA
  New-Item -ItemType File "$env:ProgramFiles\FastmediaAssistenza" | Out-Null
  $f = File-Msi "Fastmedia-Assistenza-marchio.msi" "$a.msi"
  # 3.0.9 (lavoro 90, Decisione 99): non ci si ferma piu', si resta su RustDesk ufficiale registrato e la console lo sa
  Esito "3.0.9: uscita 0 con RustDesk ufficiale (ripiego)" ((Msi "/i `"$f`"") -eq 0)
  $avvio = (Get-CimInstance Win32_Service -Filter "Name='RustDesk'").StartMode
  Esito "RustDesk com'era: programma, servizio automatico e acceso, stesso ID e sede" ((Test-Path $rd) -and (Servizio RustDesk) -eq "Running" -and $avvio -eq "Auto" -and (Id $rd) -eq $id -and (Chiave RustDesk) -eq $n.chiaveA) "$avvio $(Servizio RustDesk)"
  Esito "3.0.9: registrato con RustDesk e riga «da msi» in console" (@(Ricevuti registra).Count -eq 1 -and (Ricevuti registra)[0].programma -eq 'RustDesk' -and @(Ricevuti esito).Count -eq 1 -and (Ricevuti esito)[0].motivo -match 'RustDesk ufficiale') "$(@(Ricevuti registra).Count) $(@(Ricevuti esito).Count)"
}
"tecnici" {
  $id = RustDesk-Di-Prima $n.chiaveX
  $f = File-Msi "Fastmedia-RustDesk-Tecnici.msi" "Fastmedia-RustDesk-Tecnici-licensed-$($n.solo).msi"
  Esito "tecnici: RustDesk reimpostato, niente domande alla console" ((Msi "/i `"$f`"") -eq 0 -and (Chiave RustDesk) -eq $n.chiaveA -and -not (Test-Path ricevuti.jsonl))
  Esito "tecnici: stesso collegamento dei clienti, niente Hub" ((Uno-Solo $rd) -and -not (Test-Path "$menu\Fastmedia Hub.url")) (Testo-Collegamenti)
}
"tecnici-marchio" {
  # tecnico che ha gia' RustDesk: passa a FastmediaAssistenza con lo stesso ID e con la console come server API
  $id = RustDesk-Di-Prima $n.chiaveX
  $f = File-Msi "Fastmedia-Tecnici-marchio.msi" "Fastmedia-Tecnici-marchio-licensed-$($n.solo).msi"
  Esito "tecnici col marchio sopra RustDesk: uscita 0, niente domande alla console" ((Msi "/i `"$f`"") -eq 0 -and -not (Test-Path ricevuti.jsonl))
  Esito "stesso ID, RustDesk fermo e disattivato, servizio acceso" ((Id $fm) -eq $id -and (Fermo-Rd) -and (Servizio FastmediaAssistenza) -eq "Running") "$id $(Id $fm) $(Stato-Rd)"
  $t = Get-Content -Raw "$env:windir\ServiceProfiles\LocalService\AppData\Roaming\FastmediaAssistenza\config\FastmediaAssistenza2.toml"
  Esito "server della sede Fastmedia e console come server API" ((Chiave FastmediaAssistenza) -eq $n.chiaveA -and $t -match "api-server = 'https://console.prova.invalid'")
  Esito "un solo collegamento, niente Hub" ((Uno-Solo $fm) -and -not (Test-Path "$menu\Fastmedia Hub.url")) (Testo-Collegamenti)
  $u = File-Msi "Fastmedia-RustDesk-Tecnici.msi" "Fastmedia-RustDesk-Tecnici-licensed-$($n.solo).msi"
  Esito "poi l'MSI dei tecnici col RustDesk ufficiale: si ferma, non mette due programmi" ((Msi "/i `"$u`"") -eq 1603 -and (Fermo-Rd) -and (Id $fm) -eq $id -and (Servizio FastmediaAssistenza) -eq "Running" -and @(Prodotti).Count -eq 1)
  # tornare indietro come dice la pagina: via il pacchetto e il programma, poi l'MSI di oggi
  Esito "disinstallato il pacchetto: il programma resta (ha preso il posto di RustDesk)" ((Msi "/x $((Prodotti)[0].PSChildName)") -eq 0 -and (Test-Path $fm))
  $x = Start-Process $fm "--uninstall" -PassThru; for ($i = 0; $i -lt 60 -and (Test-Path $fm); $i++) { Start-Sleep 2 }
  Esito "poi si torna a RustDesk (3.0.9: quello fermo si riaccende, automatico, col vassoio, segno tolto)" (-not (Test-Path $fm) -and (Msi "/i `"$u`"") -eq 0 -and (Servizio RustDesk) -eq "Running" -and "$((Get-Service RustDesk).StartType)" -eq "Automatic" -and (Test-Path $vassoio) -and -not (Test-Path $segnoFermo) -and (Chiave RustDesk) -eq $n.chiaveA) (Stato-Rd)
  Esito "tornati a RustDesk: il collegamento resta uno" (Uno-Solo $rd) (Testo-Collegamenti)
}
"system" {
  # come GPO, Intune e Atera: msiexec lanciato da SYSTEM, percorso lungo
  $f = File-Msi "Fastmedia-Assistenza.msi" "$a.msi"
  $x = New-ScheduledTaskAction -Execute msiexec.exe -Argument "/i `"$f`" /qn FMCONSOLE=http://127.0.0.1:8800"
  Register-ScheduledTask -TaskName prova -Action $x -User SYSTEM -RunLevel Highest | Out-Null; Start-ScheduledTask prova
  for ($i = 0; $i -lt 150; $i++) { Start-Sleep 3; if ((Get-ScheduledTask prova).State -eq "Ready") { break } }
  Get-Content $log | ForEach-Object { Write-Host "  | $_" }
  Esito "da SYSTEM: installato, collegato, registrato" ((Get-ScheduledTaskInfo prova).LastTaskResult -eq 0 -and (Chiave RustDesk) -eq $n.chiaveA -and @(Ricevuti registra).Count -eq 1)
  # lo stesso pacchetto di nuovo, sempre da SYSTEM: il blocco per chi non e' amministratore (FmSoloAdmin) non deve fermarlo
  New-Item -ItemType Directory -Force registri | Out-Null; $ls = "$PWD\registri\system-di-nuovo.log"
  Set-ScheduledTask prova -Action (New-ScheduledTaskAction -Execute msiexec.exe -Argument "/i `"$f`" /qn /l*v `"$ls`" FMCONSOLE=http://127.0.0.1:8800") | Out-Null
  Start-ScheduledTask prova
  for ($i = 0; $i -lt 150; $i++) { Start-Sleep 3; if ((Get-ScheduledTask prova).State -eq "Ready") { break } }
  $t = "$(Get-Content -Raw $ls -EA SilentlyContinue)"
  $t -split "`r?`n" | Select-String 'AdminUser|FmSoloAdmin|MSIUSEREALADMIN' | Select-Object -First 8 | ForEach-Object { Write-Host "  | $_" }
  Esito "di nuovo da SYSTEM: reinstallato, il blocco per i non amministratori non lo ferma" ((Get-ScheduledTaskInfo prova).LastTaskResult -eq 0 -and $t -match 'Skipping action: FmSoloAdmin' -and $t -match 'Doing action: FmInstalla' -and (Chiave RustDesk) -eq $n.chiaveA)
}
"documento" {
  # le righe di docs/prova-msi-unico.md (console) con cui si prepara il file da provare a interruttore spento
  Copy-Item msi/Fastmedia-Assistenza.msi "$giu\Fastmedia-Assistenza.msi" -Force
  [IO.File]::WriteAllText("$PWD\w.txt", "# comando`r`n`$cfg = '$($n.configA)'`r`n`$controllaConsole = (`$true -and ('$($n.codiceA)' -ne ''))`r`n")
  function Read-Host($x) { "irm http://127.0.0.1:8800/w/$($n.codiceA) | iex" }
  $t = (Get-Content -Raw prove/prepara-prova.ps1).Replace("'IMPRONTA'", "'$((Get-FileHash msi/Fastmedia-Assistenza.msi).Hash)'")
  & ([scriptblock]::Create($t))
  Esito "testo della sede uguale a quello della console" ($global:sede -ceq $n.interna)
  $f = "$giu\Fastmedia-Assistenza-Prova-licensed-$($global:sede).msi"
  Esito "file preparato: si installa e collega" ((Test-Path $f) -and (Msi "/i `"$f`"") -eq 0 -and (Chiave RustDesk) -eq $n.chiaveA -and @(Ricevuti registra).Count -eq 1)
  Esito "impronta diversa: si ferma" ((& ([scriptblock]::Create((Get-Content -Raw prove/prepara-prova.ps1))) *>&1 | Out-String) -match 'FERMO: il file scaricato')
}
"cartelle" {
  # cartelle di SYSTEM (build di prova). L'utente qui e' amministratore: conta di chi e' la cartella e con quali permessi
  $exe = "$env:TEMP\FastmediaInstalla.exe"; Copy-Item msi/FastmediaInstalla.exe $exe; $stato = "$env:ProgramData\Fastmedia"
  function Chiusa($d) { $a = Get-Acl $d; $a.AreAccessRulesProtected -and $a.Owner -match 'SYSTEM|Administrators' -and -not @($a.Access | Where-Object { $_.IdentityReference -notmatch 'SYSTEM|Administrators' }).Count }
  $p = Start-Process $exe "prova --prova cartelle" -Wait -PassThru; $t = "$(Select-String -Path $log -SimpleMatch 'prova temp: ' | Select-Object -Last 1 | % Line)" -replace '.*prova temp: ', ''
  Write-Host "  temporanea dei programmi lanciati: $t"; $temp = ($t -split ';')[0]
  Esito "TEMP e TMP dei programmi lanciati: una cartella nostra" ($p.ExitCode -eq 0 -and $t -eq "$stato\temp;$stato\temp") $t
  Esito "cartella temporanea chiusa agli utenti normali" ((Test-Path $temp) -and (Chiusa $temp))
  # la cartella compare, di un altro proprietario, fra il controllo e la creazione
  Remove-Item $stato -Recurse -Force; $u = "$stato-di-un-utente"; New-Item -ItemType Directory $u | Out-Null; Set-Content "$u\piantato.txt" x
  icacls $u /setowner "*S-1-5-32-545" | Out-Null; Esito "cartella di prova di un altro proprietario" ((Get-Acl $u).Owner -match 'Users') (Get-Acl $u).Owner
  $p = Start-Process $exe "prova --prova cartelle" -Wait -PassThru
  Esito "cartella comparsa all'ultimo momento: messa da parte, la nostra e' di SYSTEM o Administrators e chiusa" ($p.ExitCode -eq 0 -and (Test-Path $stato) -and -not (Test-Path $u) -and (Chiusa $stato) -and -not (Test-Path "$stato\piantato.txt") -and @(Get-ChildItem "$stato.non-fidata-*").Count -eq 1) (Get-Acl $stato).Owner
}
"corto-tecnici" {
  # 3.0.6 (Decisione 88): Fastmedia-Tecnici.msi, niente dopo. Tecnico che ha gia' RustDesk di un altro server
  $id = RustDesk-Di-Prima $n.chiaveX
  $f = File-Msi "Fastmedia-Tecnici-marchio.msi" "Fastmedia-Tecnici.msi"
  Esito "tecnici col nome corto (Fastmedia-Tecnici.msi): uscita 0, niente domande alla console" ((Msi "/i `"$f`"") -eq 0 -and -not (Test-Path ricevuti.jsonl))
  Esito "stesso ID, RustDesk fermo e disattivato, FastmediaAssistenza acceso" ((Id $fm) -eq $id -and (Fermo-Rd) -and (Servizio FastmediaAssistenza) -eq "Running") "$id $(Id $fm) $(Stato-Rd)"
  $t = Get-Content -Raw "$env:windir\ServiceProfiles\LocalService\AppData\Roaming\FastmediaAssistenza\config\FastmediaAssistenza2.toml"
  Esito "server Fastmedia scritto nell'MSI, console come server API" ((Chiave FastmediaAssistenza) -eq $n.fmChiave -and $t -match "custom-rendezvous-server = '$([regex]::Escape($n.fmHost))'" -and $t -match "api-server = '$([regex]::Escape($n.fmConsole))'") $t
  Esito "nel nostro registro: server Fastmedia dell'MSI" (Select-String -Path $log -SimpleMatch "uso il server Fastmedia ($($n.fmHost))" -Quiet)
  Esito "un solo collegamento, niente Hub" ((Uno-Solo $fm) -and -not (Test-Path "$menu\Fastmedia Hub.url")) (Testo-Collegamenti)
  Esito "riparazione da App installate: stesso server" ((Msi "/i $((Prodotti)[0].PSChildName) REINSTALL=ALL REINSTALLMODE=omus") -eq 0 -and (Chiave FastmediaAssistenza) -eq $n.fmChiave -and (Id $fm) -eq $id)
}
"corto-cliente" {
  # 3.0.6: file della pagina download col nome corto, Fastmedia-Assistenza-licensed-<codice>.msi, su un PC vuoto
  $c = $n.codiceA; $nome = "Fastmedia-Assistenza-licensed-$c.msi"
  Esito "nome corto sotto i 70 caratteri ($($nome.Length))" ($nome.Length -lt 70)
  $f = File-Msi "Fastmedia-Assistenza-marchio.msi" ($nome -replace '\.msi$', ' (1).msi')
  Esito "nome corto: uscita 0" ((Msi "/i `"$f`"") -eq 0)
  $id = Id $fm; $r = @(Ricevuti registra)
  $t = Get-Content -Raw "$env:windir\ServiceProfiles\LocalService\AppData\Roaming\FastmediaAssistenza\config\FastmediaAssistenza2.toml"
  Esito "FastmediaAssistenza acceso, collegato al server Fastmedia dell'MSI" ((Servizio FastmediaAssistenza) -eq "Running" -and (Chiave FastmediaAssistenza) -eq $n.fmChiave -and $t -match "custom-rendezvous-server = '$([regex]::Escape($n.fmHost))'" -and $t -match "api-server = '$([regex]::Escape($n.fmApi))'") $t
  Esito "Decisione 56: chiesto alla console col codice" (@(Ricevuti controlla).Count -eq 1 -and (Ricevuti controlla)[0].code -eq $c)
  Esito "PC in console con l'accesso diretto: registrato con ID, password e codice" ($r.Count -eq 1 -and $r[0].id -eq $id -and $r[0].password.Length -eq 20 -and $r[0].code -eq $c) "$($r.Count) $id"
  Esito "il codice non e' nel nostro registro" (-not (Select-String -Path $log -SimpleMatch $c -Quiet))
  Esito "codice ricordato per la riparazione, chiave leggibile solo da SYSTEM e amministratori" ((Get-ItemProperty HKLM:\SOFTWARE\Fastmedia\Assistenza -Name Sede).Sede -eq $c -and -not @((Get-Acl HKLM:\SOFTWARE\Fastmedia\Assistenza).Access | Where-Object { $_.IdentityReference -notmatch 'SYSTEM|Administrators' }).Count)
  Esito "riparazione da App installate: stesso server e stesso codice" ((Msi "/i $((Prodotti)[0].PSChildName) REINSTALL=ALL REINSTALLMODE=omus") -eq 0 -and @(Ricevuti registra).Count -eq 2 -and (Ricevuti registra)[1].code -eq $c -and (Chiave FastmediaAssistenza) -eq $n.fmChiave)
  # lo stesso server col nome lungo di oggi (file gia' scaricati): vale come prima
  $g = File-Msi "Fastmedia-Assistenza-marchio.msi" "Fastmedia-Assistenza-Fastmedia-licensed-$($n.fmLunga).msi"
  Esito "poi il nome lungo dello stesso server: uscita 0, stesso server, stesso ID, stesso codice" ((Msi "/i `"$g`"") -eq 0 -and (Chiave FastmediaAssistenza) -eq $n.fmChiave -and (Id $fm) -eq $id -and @(Ricevuti registra)[-1].code -eq $c)
  Esito "disinstallazione: tolto" ((Msi "/x $((Prodotti)[0].PSChildName)") -eq 0)
  for ($i = 0; $i -lt 60 -and (Test-Path $fm); $i++) { Start-Sleep 2 }
  Esito "FastmediaAssistenza e sede ricordata tolti" (-not (Test-Path $fm) -and -not (Get-ItemProperty HKLM:\SOFTWARE\Fastmedia\Assistenza -Name Sede -EA SilentlyContinue))
  # niente nel nome (Fastmedia-Assistenza.msi, solo programma del server Fastmedia): server dell'MSI, niente accesso diretto
  Remove-Item ricevuti.jsonl -EA SilentlyContinue
  $h = File-Msi "Fastmedia-Assistenza.msi" "Fastmedia-Assistenza.msi"
  Esito "Fastmedia-Assistenza.msi: server Fastmedia dell'MSI, niente console (non c'e' codice)" ((Msi "/i `"$h`"") -eq 0 -and (Servizio RustDesk) -eq "Running" -and (Chiave RustDesk) -eq $n.fmChiave -and -not (Test-Path ricevuti.jsonl))
  Esito "disinstallazione: RustDesk tolto (prima non c'era)" ((Msi "/x $((Prodotti)[0].PSChildName)") -eq 0)
  for ($i = 0; $i -lt 60 -and (Test-Path $rd); $i++) { Start-Sleep 2 }
  # codice che la console non conosce (cambiato o tolto): si ferma prima di toccare il PC
  Risposte @{ controlla = @{ stato = 404; error = "codice" }; registra = @{ ok = $true; giro = $false } }
  $k = File-Msi "Fastmedia-Assistenza.msi" "Fastmedia-Assistenza-licensed-$($n.codiceB).msi"
  Esito "codice sconosciuto alla console (404): si ferma (1603), niente installato" ((Msi "/i `"$k`"") -eq 1603 -and -not (Test-Path $rd) -and -not (Test-Path $fm) -and @(Prodotti).Count -eq 0 -and -not @(Ricevuti registra | Where-Object { $_.code -eq $n.codiceB }).Count)
}
"dedicato-riparazione" {
  # 3.0.6: il server Fastmedia dell'MSI viene per ultimo. Un PC di un server dedicato (nome lungo) resta li' anche riparando
  $f = File-Msi "Fastmedia-Assistenza.msi" "Fastmedia-Assistenza-Sede-B-licensed-$($n.dedicata).msi"
  Esito "server dedicato col nome lungo: uscita 0, collegato a B" ((Msi "/i `"$f`"") -eq 0 -and (Chiave RustDesk) -eq $n.chiaveB) (Chiave RustDesk)
  Esito "riparazione da App installate (nome senza sede): resta su B" ((Msi "/i $((Prodotti)[0].PSChildName) REINSTALL=ALL REINSTALLMODE=omus") -eq 0 -and (Chiave RustDesk) -eq $n.chiaveB) (Chiave RustDesk)
  $g = File-Msi "Fastmedia-Assistenza.msi" "qualsiasi.msi"
  Esito "stesso MSI rinominato senza sede: resta su B (sede ricordata), non va sul server Fastmedia" ((Msi "/i `"$g`"") -eq 0 -and (Chiave RustDesk) -eq $n.chiaveB) (Chiave RustDesk)
}
"passaggio-153" {
  # RustDesk 1.5.3 (quello dei PC di oggi) sul server Fastmedia -> FastmediaAssistenza 1.5.5 col nome corto, stesso ID
  $s153 = "$env:TEMP\rustdesk-1.5.3-x86_64.exe"
  Invoke-WebRequest "https://github.com/rustdesk/rustdesk/releases/download/1.5.3/rustdesk-1.5.3-x86_64.exe" -OutFile $s153 -UseBasicParsing
  Esito "RustDesk 1.5.3 ufficiale (impronta)" ((Get-FileHash $s153 -Algorithm SHA256).Hash -eq "523BA0EFBF62A21739961B62C7DAAFFB44D3DA86139C546B364FD4E1333ED249")
  $id = RustDesk-Di-Prima $n.fmChiave $s153
  $v = "$((Get-Item $rd).VersionInfo.ProductVersion)"
  Esito "RustDesk 1.5.3 installato e acceso (ID $id, versione $v)" ($id.Length -ge 8 -and $v -like "1.5.3*" -and (Servizio RustDesk) -eq "Running") $v
  $f = File-Msi "Fastmedia-Assistenza-marchio.msi" "Fastmedia-Assistenza-licensed-$($n.codiceA).msi"
  Esito "passaggio col nome corto: uscita 0" ((Msi "/i `"$f`"") -eq 0)
  Esito "stesso ID ($id), RustDesk fermo e disattivato, FastmediaAssistenza acceso sul server Fastmedia" ((Id $fm) -eq $id -and (Fermo-Rd) -and (Servizio FastmediaAssistenza) -eq "Running" -and (Chiave FastmediaAssistenza) -eq $n.fmChiave) "$(Id $fm)"
  Esito "FastmediaAssistenza $($pacchetti.marchio.release) (RustDesk $($pacchetti.marchio.versione))" ((Get-Content -Raw "$env:ProgramData\Fastmedia\programma-release.txt").Trim() -eq $pacchetti.marchio.release -and "$((Get-Item $fm).VersionInfo.ProductVersion)" -like "$($pacchetti.marchio.versione)*") "$((Get-Item $fm).VersionInfo.ProductVersion)"
  Esito "registrato col codice e lo stesso ID" (@(Ricevuti registra).Count -eq 1 -and (Ricevuti registra)[0].id -eq $id -and (Ricevuti registra)[0].code -eq $n.codiceA)
  Esito "un solo collegamento, apre FastmediaAssistenza" (Uno-Solo $fm) (Testo-Collegamenti)
}
"aggiorna-fm3" {
  # PC con FastmediaAssistenza fm3 messo dall'MSI 3.0.5 pubblicato (byte veri della release, GENERICO=1: niente console)
  $v = "$env:TEMP\Fastmedia-Assistenza-marchio-3.0.5.msi"
  Invoke-WebRequest "https://github.com/SimoneCalamita20/fastmedia-client/releases/download/msi-v3.0.5/Fastmedia-Assistenza-marchio.msi" -OutFile $v -UseBasicParsing
  Esito "MSI 3.0.5 pubblicato (impronta)" ((Get-FileHash $v -Algorithm SHA256).Hash -eq "ACAB8BA1BBB50670F09FF2BFF7A125A8A499AF6EBA4C1B3C7F7506188A8851B5")
  Esito "3.0.5 installato: FastmediaAssistenza fm3" ((Msi "/i `"$v`" GENERICO=1") -eq 0 -and (Test-Path $fm) -and (Get-Content -Raw "$env:ProgramData\Fastmedia\programma-release.txt").Trim() -eq "v1.5.3-fm3" -and (Prodotti)[0].DisplayVersion -eq "3.0.5")
  for ($i = 0; $i -lt 30 -and (Servizio FastmediaAssistenza) -ne "Running"; $i++) { Start-Sleep 2 }
  $id = Id $fm; $v3 = "$((Get-Item $fm).VersionInfo.ProductVersion)"
  Esito "fm3 acceso (ID $id, versione $v3)" ($id.Length -ge 8 -and $v3 -like "1.5.3*") $v3
  $f = File-Msi "Fastmedia-Assistenza-marchio.msi" "Fastmedia-Assistenza-licensed-$($n.codiceA).msi"
  Esito "3.0.6 col nome corto sopra la 3.0.5: uscita 0" ((Msi "/i `"$f`"") -eq 0)
  $v4 = "$((Get-Item $fm).VersionInfo.ProductVersion)"
  Esito "FastmediaAssistenza aggiornato a $($pacchetti.marchio.release) ($v4), stesso ID, acceso" ((Get-Content -Raw "$env:ProgramData\Fastmedia\programma-release.txt").Trim() -eq $pacchetti.marchio.release -and $v4 -like "$($pacchetti.marchio.versione)*" -and (Id $fm) -eq $id -and (Servizio FastmediaAssistenza) -eq "Running") "$v4 $(Id $fm)"
  Esito "una voce sola in App installate, versione $($pacchetti.versione)" (@(Prodotti).Count -eq 1 -and (Prodotti)[0].DisplayVersion -eq $pacchetti.versione) (@(Prodotti | % DisplayVersion) -join ',')
  Esito "collegato al server Fastmedia dell'MSI e registrato col codice" ((Chiave FastmediaAssistenza) -eq $n.fmChiave -and @(Ricevuti registra).Count -eq 1 -and (Ricevuti registra)[0].id -eq $id -and (Ricevuti registra)[0].code -eq $n.codiceA)
  Esito "nessun RustDesk accanto, un solo collegamento" (-not (Test-Path $rd) -and (Uno-Solo $fm)) (Testo-Collegamenti)
}
"aggiorna-306" {
  # 3.0.7 (lavoro 81): PC con la 3.0.6 (build di prova dello stesso sorgente della release msi-v3.0.6, con la console finta) e il
  # controllo giornaliero acceso. Aggiornando: via la cartella «Fastmedia Assistenza», attivita' ancora li' e funzionante,
  # icone nella cartella nuova; poi la disinstallazione da «App installate» non lascia niente
  Risposte ($si + @{ } | ForEach-Object { $x = $_.Clone(); $x["registra"] = @{ ok = $true; segreto = "segretofintodiprova12345"; giro = $true; giro_script = "# controllo finto`r`nexit 0" }; $x })
  $v = File-Msi "v306/Fastmedia-Assistenza.msi" "$a.msi"
  Esito "3.0.6 installata col controllo giornaliero" ((Msi "/i `"$v`"") -eq 0 -and (Prodotti)[0].DisplayVersion -eq "3.0.6" -and (Giro-Info) -match 'giro\.ps1') (Giro-Info)
  Esito "3.0.6: file dell'MSI in «Fastmedia Assistenza», icone li'" ((Test-Path "$vecchia\FastmediaInstalla.exe") -and -not (Test-Path $cartella) -and (Icone-In $vecchia)) (@(Icone) -join ' | ')
  $id = Id $rd
  $f = File-Msi "Fastmedia-Assistenza.msi" "$a.msi"
  Esito "3.0.7 sopra la 3.0.6: uscita 0" ((Msi "/i `"$f`"") -eq 0)
  Write-Host "  cartelle: $(@(Get-ChildItem $env:ProgramFiles -Filter 'Fastmedia*' | % Name) -join ', ')"
  Esito "una voce sola in App installate, versione $($pacchetti.versione)" (@(Prodotti).Count -eq 1 -and (Prodotti)[0].DisplayVersion -eq $pacchetti.versione) (@(Prodotti | % DisplayVersion) -join ',')
  Esito "cartella vecchia tolta (o da togliere al riavvio, se il --tray della 3.0.6 la tiene), file nella cartella nuova" ((Vecchia-Sparita) -and (Test-Path "$cartella\FastmediaInstalla.exe") -and (Test-Path "$cartella\fastmedia.ico")) (@(Get-ChildItem $env:ProgramFiles -Filter 'Fastmedia*' | % Name) -join ', ')
  Esito "stesso ID, stesso server, registrato di nuovo" ((Id $rd) -eq $id -and (Chiave RustDesk) -eq $n.chiaveA -and @(Ricevuti registra).Count -eq 2)
  Esito "icone dei collegamenti e di Fastmedia Hub nella cartella nuova" (Icone-In $cartella) (@(Icone) -join ' | ')
  Esito "un solo collegamento" (Uno-Solo $rd) (Testo-Collegamenti)
  Esito "la cartella nuova non la tiene in uso nessuno (il --tray non lavora piu' li')" (Cartella-Libera)
  # l'attivita' lancia giro.ps1 nella cartella di SYSTEM, non un file della cartella dell'MSI: deve esserci e girare
  $g = Giro-Info; Write-Host "  attivita': $g"
  Esito "attivita' del controllo giornaliero: c'e', lancia giro.ps1, niente cartelle dell'MSI" ($g -match 'giro\.ps1' -and $g -notmatch 'Fastmedia Assistenza\\|Fastmedia Installazione') $g
  Start-ScheduledTask -TaskName 'Fastmedia Assistenza - controllo giornaliero'
  for ($i = 0; $i -lt 60; $i++) { Start-Sleep 2; $ti = Get-ScheduledTaskInfo -TaskName 'Fastmedia Assistenza - controllo giornaliero'; if ((Get-ScheduledTask -TaskName 'Fastmedia Assistenza - controllo giornaliero').State -eq 'Ready' -and $ti.LastRunTime -gt (Get-Date).AddMinutes(-5)) { break } }
  Esito "attivita' lanciata dopo l'aggiornamento: finisce con 0" ($ti.LastTaskResult -eq 0) "$($ti.LastTaskResult) $($ti.LastRunTime)"
  Esito "disinstallazione da App installate: uscita 0" ((Msi "/x $((Prodotti)[0].PSChildName)") -eq 0)
  for ($i = 0; $i -lt 60 -and (Test-Path $rd); $i++) { Start-Sleep 2 }
  Esito "niente resti: RustDesk, cartelle dell'MSI (la vecchia al piu' da togliere al riavvio), attivita', voce in App installate" (-not (Test-Path $rd) -and -not (Test-Path $cartella) -and (Vecchia-Sparita) -and -not (Giro-Info) -and -not @(Prodotti).Count -and -not (Testo-Collegamenti)) "$(@(Get-ChildItem $env:ProgramFiles -Filter 'Fastmedia*' | % Name) -join ', ') / $(Giro-Info) / $(Testo-Collegamenti)"
}
"aggiorna-306-pubblicato" {
  # 3.0.7 (lavoro 81): i byte veri della release msi-v3.0.6 (GENERICO=1: niente console) e poi la 3.0.7 col nome corto
  $v = "$env:TEMP\Fastmedia-Assistenza-marchio-3.0.6.msi"
  Invoke-WebRequest "https://github.com/SimoneCalamita20/fastmedia-client/releases/download/msi-v3.0.6/Fastmedia-Assistenza-marchio.msi" -OutFile $v -UseBasicParsing
  Esito "MSI 3.0.6 pubblicato (impronta)" ((Get-FileHash $v -Algorithm SHA256).Hash -eq "94C0162DC1B299BC7DE3062D8E861527B00CACDDA75FA456BDE4BEBD3D35FDE3")
  Esito "3.0.6 installata: FastmediaAssistenza, file in «Fastmedia Assistenza»" ((Msi "/i `"$v`" GENERICO=1") -eq 0 -and (Test-Path $fm) -and (Prodotti)[0].DisplayVersion -eq "3.0.6" -and (Test-Path "$vecchia\FastmediaInstalla.exe"))
  for ($i = 0; $i -lt 30 -and (Servizio FastmediaAssistenza) -ne "Running"; $i++) { Start-Sleep 2 }
  $id = Id $fm
  $f = File-Msi "Fastmedia-Assistenza-marchio.msi" "Fastmedia-Assistenza-licensed-$($n.codiceA).msi"
  Esito "3.0.7 col nome corto sopra la 3.0.6 pubblicata: uscita 0" ((Msi "/i `"$f`"") -eq 0)
  Esito "una voce sola, versione $($pacchetti.versione); cartella vecchia tolta (o al riavvio), file nella nuova" (@(Prodotti).Count -eq 1 -and (Prodotti)[0].DisplayVersion -eq $pacchetti.versione -and (Vecchia-Sparita) -and (Test-Path "$cartella\FastmediaInstalla.exe")) "$(@(Prodotti | % DisplayVersion) -join ',') / $(@(Get-ChildItem $env:ProgramFiles -Filter 'Fastmedia*' | % Name) -join ', ')"
  Esito "la cartella nuova non la tiene in uso nessuno" (Cartella-Libera)
  Esito "stesso ID, collegato al server Fastmedia dell'MSI, un solo collegamento" ((Id $fm) -eq $id -and (Chiave FastmediaAssistenza) -eq $n.fmChiave -and (Uno-Solo $fm)) "$(Id $fm) $(Testo-Collegamenti)"
  Esito "disinstallazione: uscita 0" ((Msi "/x $((Prodotti)[0].PSChildName)") -eq 0)
  for ($i = 0; $i -lt 90 -and (Test-Path $fm); $i++) { Start-Sleep 2 }
  Esito "niente resti: FastmediaAssistenza, cartelle dell'MSI (la vecchia al piu' da togliere al riavvio), voce in App installate" (-not (Test-Path $fm) -and -not (Test-Path $cartella) -and (Vecchia-Sparita) -and -not @(Prodotti).Count) (@(Get-ChildItem $env:ProgramFiles -Filter 'Fastmedia*' | % Name) -join ', ')
}
"giro-marchio" {
  # lavoro 83: PC con FastmediaAssistenza fm4 messo dall'MSI 3.0.7 (build di prova, console finta) col controllo giornaliero.
  # La release «piu' nuova» di prova (v1.5.5-fm5) e' un file locale del runner: sono i byte di fm4, serviti dalla console
  # finta. Nella copia di giro.ps1 di questo caso cambia SOLO l'indirizzo delle release (nessuna release vera toccata).
  $g = [IO.File]::ReadAllText("$PWD\prove\giro.ps1").Replace('https://github.com/SimoneCalamita20/fastmedia-client/releases/download/$rel/', 'http://127.0.0.1:8800/rel/$rel/').Replace('https://github.com/SimoneCalamita20/fastmedia-client/releases/download/$sr/', 'http://127.0.0.1:8800/rel/$sr/')
  Esito "copia di prova di giro.ps1: cambiato solo l'indirizzo delle release" ($g.Contains('http://127.0.0.1:8800/rel/$rel/FastmediaAssistenza.exe') -and $g.Contains('http://127.0.0.1:8800/rel/$sr/giro.ps1') -and -not $g.Contains('fastmedia-client/releases') -and $g.Length -gt 15000)
  $src = "msi/programmi/FastmediaAssistenza.exe"
  if (-not (Test-Path $src)) { $src = "$env:TEMP\fm4.exe"; Invoke-WebRequest $pacchetti.marchio.da -OutFile $src -UseBasicParsing }
  New-Item -ItemType Directory -Force rel-prova | Out-Null
  foreach ($r in "v1.5.5-fm5", "v1.5.5-fm3") { Copy-Item $src "rel-prova\$r.exe" -Force }
  Esito "release di prova pronte (byte di fm4, impronta $($FM4_SHA.Substring(0, 8)))" ((Get-FileHash "rel-prova\v1.5.5-fm5.exe" -Algorithm SHA256).Hash.ToLower() -eq $FM4_SHA)
  $x = $si.Clone(); $x["registra"] = @{ ok = $true; segreto = "segretofintodiprova12345"; giro = $true; giro_script = $g }; Risposte $x
  $f = File-Msi "Fastmedia-Assistenza-marchio.msi" "Fastmedia-Assistenza-licensed-$($n.codiceA).msi"
  Esito "MSI 3.0.7 col logo e il controllo giornaliero: uscita 0" ((Msi "/i `"$f`"") -eq 0 -and (Giro-Info) -match 'giro\.ps1') (Giro-Info)
  Aspetta-Giro   # il primo giro lo lancia l'MSI
  for ($i = 0; $i -lt 30 -and (Servizio FastmediaAssistenza) -ne "Running"; $i++) { Start-Sleep 2 }
  $id = Id $fm; $srv = Server-Fm; $acc = Accesso-Fm; $orma = Orma-Fm
  Write-Host "  prima: ID $id, server $srv, versione $(Ver-Fm), segno $(Segno), orma $orma"
  Esito "fm4 installato col segno $($pacchetti.marchio.release), registrato con la password" ($id.Length -ge 8 -and (Segno) -eq $pacchetti.marchio.release -and (Dll-Fm) -eq $DLL_FM4 -and (Accesso-Fm).Length -gt 20 -and @(Ricevuti registra).Count -eq 1 -and (Ricevuti registra)[0].id -eq $id -and (Ricevuti registra)[0].programma -eq 'FastmediaAssistenza') $acc
  $r = @(Ricevuti giro)
  Esito "primo giro dell'MSI: manda programma FastmediaAssistenza e release" ($r.Count -ge 1 -and $r[-1].programma -eq 'FastmediaAssistenza' -and $r[-1].release -eq $pacchetti.marchio.release -and $r[-1].id -eq $id -and $r[-1].sistema -eq 'windows') "$($r.Count) $($r[-1].programma) $($r[-1].release)"

  Write-Host "----- impronta sbagliata -----"
  Risposta-Giro @{ release = "v1.5.5-fm5"; sha256 = ("0" * 64) }; Lancia-Giro
  $e = @(Esiti-Giro)
  Esito "impronta sbagliata: scaricato ma niente installato, segnalato alla console" ((Scaricati) -contains '/rel/v1.5.5-fm5/FastmediaAssistenza.exe' -and $e.Count -eq 1 -and $e[0].esito.stato -eq 'errore' -and $e[0].esito.dettaglio -match 'impronta' -and $e[0].esito.versione -eq 'v1.5.5-fm5' -and $e[0].programma -eq 'FastmediaAssistenza') ($e | ConvertTo-Json -Compress -Depth 3)
  Esito "impronta sbagliata: programma uguale (file, segno, ID, server, accesso), file scaricato tolto" ((Orma-Fm) -eq $orma -and (Segno) -eq $pacchetti.marchio.release -and (Id $fm) -eq $id -and (Server-Fm) -eq $srv -and (Accesso-Fm) -eq $acc -and (Senza-Resti) -and (Servizio FastmediaAssistenza) -eq "Running") "$(Orma-Fm) $(Segno)"

  Write-Host "----- release piu' vecchia (mai indietro) -----"
  $nS = @(Scaricati).Count; $nE = @(Esiti-Giro).Count
  Risposta-Giro @{ release = "v1.5.5-fm3"; sha256 = $FM4_SHA }; Lancia-Giro
  Esito "release piu' vecchia di quella installata: niente scaricato, niente installato" (@(Scaricati).Count -eq $nS -and @(Esiti-Giro).Count -eq $nE -and (Orma-Fm) -eq $orma -and (Segno) -eq $pacchetti.marchio.release -and (Select-String -Path $giroLog -SimpleMatch "release v1.5.5-fm3 non piu' nuova" -Quiet))

  Write-Host "----- release storpiata -----"
  Risposta-Giro @{ release = "v1.5.5-fm5`"; calc; `""; sha256 = $FM4_SHA }; Lancia-Giro
  $e = @(Esiti-Giro)
  Esito "release storpiata: niente scaricato, errore «release non valida» senza ripeterla" (@(Scaricati).Count -eq $nS -and $e.Count -eq $nE + 1 -and $e[-1].esito.dettaglio -eq 'release non valida' -and $e[-1].esito.versione -eq '' -and (Orma-Fm) -eq $orma) ($e[-1] | ConvertTo-Json -Compress -Depth 3)

  Write-Host "----- release piu' nuova con l'impronta giusta -----"
  Risposta-Giro @{ release = "v1.5.5-fm5"; sha256 = $FM4_SHA }; Lancia-Giro
  for ($i = 0; $i -lt 30 -and (Servizio FastmediaAssistenza) -ne "Running"; $i++) { Start-Sleep 2 }
  $e = @(Esiti-Giro)
  Write-Host "  dopo: ID $(Id $fm), server $(Server-Fm), versione $(Ver-Fm), segno $(Segno), orma $(Orma-Fm)"
  Esito "aggiornato: esito «ok» alla console con la release nuova" ($e.Count -eq $nE + 2 -and $e[-1].esito.stato -eq 'ok' -and $e[-1].esito.versione -eq 'v1.5.5-fm5' -and $e[-1].release -eq 'v1.5.5-fm5') ($e[-1] | ConvertTo-Json -Compress -Depth 3)
  Esito "aggiornato: programma reinstallato, segno v1.5.5-fm5, file scaricato tolto" ((Orma-Fm) -ne $orma -and (Segno) -eq 'v1.5.5-fm5' -and (Ver-Fm) -like "1.5.5*" -and (Senza-Resti)) "$(Orma-Fm) $(Segno)"
  Esito "aggiornato: stesso ID ($id), stesso server, stessa password e stesso modo di accesso, acceso" ((Id $fm) -eq $id -and (Server-Fm) -eq $srv -and (Accesso-Fm) -eq $acc -and (Servizio FastmediaAssistenza) -eq "Running") "$(Id $fm) | $(Server-Fm) | $(Accesso-Fm)"
  Esito "aggiornato: nessun RustDesk, un solo collegamento" (-not (Test-Path $rd) -and (Uno-Solo $fm)) (Testo-Collegamenti)

  Write-Host "----- il giorno dopo: stessa release -----"
  $nS = @(Scaricati).Count; $nE = @(Esiti-Giro).Count; $orma = Orma-Fm
  Lancia-Giro
  $r = @(Ricevuti giro)
  Esito "giorno dopo: manda la release nuova, niente di nuovo da installare" ($r[-1].release -eq 'v1.5.5-fm5' -and @(Scaricati).Count -eq $nS -and @(Esiti-Giro).Count -eq $nE -and (Orma-Fm) -eq $orma)
}
"giro-fm3-fm4" {
  # lavoro 83: cambio vero di programma. FastmediaAssistenza fm3 (RustDesk 1.5.3) messo dall'MSI 3.0.5 pubblicato, giro.ps1
  # generato dalla console SENZA modifiche (scarica dalla release vera v1.5.5-fm4), lanciato come SYSTEM come fa l'MSI
  $v = "$env:TEMP\Fastmedia-Assistenza-marchio-3.0.5.msi"
  Invoke-WebRequest "https://github.com/SimoneCalamita20/fastmedia-client/releases/download/msi-v3.0.5/Fastmedia-Assistenza-marchio.msi" -OutFile $v -UseBasicParsing
  Esito "MSI 3.0.5 pubblicato (impronta)" ((Get-FileHash $v -Algorithm SHA256).Hash -eq "ACAB8BA1BBB50670F09FF2BFF7A125A8A499AF6EBA4C1B3C7F7506188A8851B5")
  Esito "3.0.5 installato: FastmediaAssistenza fm3" ((Msi "/i `"$v`" GENERICO=1") -eq 0 -and (Segno) -eq "v1.5.3-fm3" -and (Dll-Fm) -eq $DLL_FM3)
  for ($i = 0; $i -lt 30 -and (Servizio FastmediaAssistenza) -ne "Running"; $i++) { Start-Sleep 2 }
  # accesso diretto come lo mette il comando: password permanente (il servizio la salva cifrata)
  & $fm --password "ProvaLavoro83-abcdefgh" | Out-Null; Start-Sleep 5
  $id = Id $fm; $srv = Server-Fm; $acc = Accesso-Fm
  Write-Host "  prima: ID $id, server $srv, versione $(Ver-Fm), segno $(Segno), accesso $acc"
  Esito "fm3 acceso con la password permanente (ID $id)" ($id.Length -ge 8 -and (Ver-Fm) -like "1.5.3*" -and (Toml 'FastmediaAssistenza.toml' 'password').Length -gt 10) $acc
  New-Item -ItemType Directory -Force $giroDir | Out-Null
  [IO.File]::WriteAllText("$giroDir\giro.ps1", [IO.File]::ReadAllText("$PWD\prove\giro.ps1"), (New-Object Text.UTF8Encoding $true))
  Set-Content "$giroDir\pc-segreto.txt" "segretofintodiprova12345" -NoNewline; Set-Content "$giroDir\pc-id.txt" $id -NoNewline
  $az = New-ScheduledTaskAction -Execute powershell.exe -Argument "-NoProfile -NonInteractive -ExecutionPolicy Bypass -File `"$giroDir\giro.ps1`""
  Register-ScheduledTask -TaskName $TASK -Action $az -User SYSTEM -RunLevel Highest -Force | Out-Null
  Esito "giro.ps1 generato dalla console, senza modifiche (indirizzo vero delle release)" ((Get-Content -Raw "$giroDir\giro.ps1").Contains('https://github.com/SimoneCalamita20/fastmedia-client/releases/download/$rel/FastmediaAssistenza.exe'))
  Risposta-Giro @{ release = $pacchetti.marchio.release; sha256 = $FM4_SHA }; Lancia-Giro
  for ($i = 0; $i -lt 30 -and (Servizio FastmediaAssistenza) -ne "Running"; $i++) { Start-Sleep 2 }
  $e = @(Esiti-Giro); $r = @(Ricevuti giro)
  Write-Host "  dopo: ID $(Id $fm), server $(Server-Fm), versione $(Ver-Fm), segno $(Segno), accesso $(Accesso-Fm)"
  Esito "prima chiamata: programma FastmediaAssistenza, release v1.5.3-fm3, versione 1.5.3" ($r.Count -ge 1 -and $r[0].programma -eq 'FastmediaAssistenza' -and $r[0].release -eq 'v1.5.3-fm3' -and $r[0].versione -like '1.5.3*')
  Esito "aggiornato a $($pacchetti.marchio.release): esito «ok» da v1.5.3-fm3" ($e.Count -eq 1 -and $e[0].esito.stato -eq 'ok' -and $e[0].esito.versione -eq $pacchetti.marchio.release -and $e[0].esito.dettaglio -eq 'da v1.5.3-fm3') ($e | ConvertTo-Json -Compress -Depth 3)
  Esito "programma davvero cambiato: librustdesk.dll di fm4, RustDesk 1.5.5 dentro, segno nuovo" ((Dll-Fm) -eq $DLL_FM4 -and (Ver-Fm) -like "1.5.5*" -and (Segno) -eq $pacchetti.marchio.release) "$(Dll-Fm) $(Ver-Fm) $(Segno)"
  Esito "stesso ID, stesso server, stessa password e stesso modo di accesso, acceso" ((Id $fm) -eq $id -and (Server-Fm) -eq $srv -and (Accesso-Fm) -eq $acc -and (Servizio FastmediaAssistenza) -eq "Running") "$(Id $fm) | $(Server-Fm) | $(Accesso-Fm)"
  Esito "file scaricato tolto, nessun RustDesk" ((Senza-Resti) -and -not (Test-Path $rd))
}
"giro-script" {
  # lavoro 84 (Decisione 96): controllo ogni 6 ore e script che si aggiorna da solo. Le release «giro-vN» di prova sono file
  # locali serviti dalla console finta (lavoro 90: lo script del codice e' giro-v2, qui si prova v3 e v4); nella copia dello script cambia solo l'indirizzo (come in giro-marchio).
  $g = [IO.File]::ReadAllText("$PWD\prove\giro.ps1").Replace('https://github.com/SimoneCalamita20/fastmedia-client/releases/download/$rel/', 'http://127.0.0.1:8800/rel/$rel/').Replace('https://github.com/SimoneCalamita20/fastmedia-client/releases/download/$sr/', 'http://127.0.0.1:8800/rel/$sr/')
  $gen = [IO.File]::ReadAllBytes("$PWD\prove\giro-generico.ps1")
  $txt2 = [Text.Encoding]::UTF8.GetString($gen, 3, $gen.Length - 3).Replace('$giroVer = 2', '$giroVer = 3').Replace('https://github.com/SimoneCalamita20/fastmedia-client/releases/download/', 'http://127.0.0.1:8800/rel/')
  New-Item -ItemType Directory -Force rel-prova | Out-Null
  [IO.File]::WriteAllText("$PWD\rel-prova\giro-v3.exe", $txt2, (New-Object Text.UTF8Encoding $true))
  $sha2 = (Get-FileHash "rel-prova\giro-v3.exe" -Algorithm SHA256).Hash
  [IO.File]::WriteAllText("$PWD\rel-prova\giro-v4.exe", $txt2.Replace('$giroVer = 3', '$giroVer = 4'), (New-Object Text.UTF8Encoding $true))
  $x = $si.Clone(); $x["registra"] = @{ ok = $true; segreto = "segretofintodiprova12345"; giro = $true; giro_script = $g }; Risposte $x
  $f = File-Msi "Fastmedia-Assistenza.msi" "$a.msi"
  Esito "MSI col controllo giornaliero: uscita 0" ((Msi "/i `"$f`"") -eq 0 -and (Giro-Info) -match 'giro\.ps1') (Giro-Info)
  Aspetta-Giro
  $r = @(Ricevuti registra)
  Esito "registrazione col programma installato (RustDesk)" ($r.Count -ge 1 -and $r[-1].programma -eq 'RustDesk') "$($r[-1].programma)"
  $t = Get-ScheduledTask -TaskName $TASK
  $tr = @($t.Triggers | Where-Object { $_.Repetition.Interval -eq 'PT6H' })
  Esito "attivita': ogni 6 ore (con ritardo a caso) e all'avvio" ($tr.Count -eq 1 -and $tr[0].RandomDelay -eq 'PT30M' -and @($t.Triggers | Where-Object { $_.CimClass.CimClassName -eq 'MSFT_TaskBootTrigger' }).Count -eq 1) (($t.Triggers | ForEach-Object { "$($_.CimClass.CimClassName) $($_.Repetition.Interval) $($_.RandomDelay)" }) -join '; ')
  $gj = Get-Content -Raw "$giroDir\giro.json" -EA SilentlyContinue | ConvertFrom-Json
  Esito "primo giro: scritto giro.json coi dati del PC, mandato giro = 2 (lavoro 90)" ($gj.master -eq 'http://127.0.0.1:8800' -and "$($gj.sede)" -eq '1' -and @(Ricevuti giro)[-1].giro -eq 2) "$($gj | ConvertTo-Json -Compress)"

  Write-Host "----- giro.json di un altro server (PC spostato col comando): lo script col nome dentro lo riscrive -----"
  [IO.File]::WriteAllText("$giroDir\giro.json", '{"master":"http://127.0.0.1:8800","sede":"9"}')
  Risposte $si; Lancia-Giro
  $gj = Get-Content -Raw "$giroDir\giro.json" -EA SilentlyContinue | ConvertFrom-Json
  Esito "giro.json riscritto coi dati di adesso (sede 1)" ("$($gj.sede)" -eq '1') "$($gj | ConvertTo-Json -Compress)"

  Write-Host "----- impronta sbagliata: lo script resta quello di prima -----"
  $prima = (Get-FileHash "$giroDir\giro.ps1").Hash
  $x = $si.Clone(); $x["giro"] = @{ ok = $true; script = @{ release = "giro-v4"; sha256 = ("0" * 64) } }; Risposte $x; Lancia-Giro
  Esito "impronta sbagliata: script uguale, niente file lasciato" ((Get-FileHash "$giroDir\giro.ps1").Hash -eq $prima -and -not (Test-Path "$giroDir\giro.ps1.nuovo") -and (Select-String -Path $giroLog -SimpleMatch "non aggiornato: impronta diversa" -Quiet))

  Write-Host "----- release valida e piu' nuova -----"
  $x = $si.Clone(); $x["giro"] = @{ ok = $true; script = @{ release = "giro-v3"; sha256 = $sha2 } }; Risposte $x; Lancia-Giro
  Esito "giro-v3: scaricato, impronta giusta, sostituito" ((Get-FileHash "$giroDir\giro.ps1").Hash -eq $sha2 -and (Select-String -Path $giroLog -SimpleMatch "aggiornato a giro-v3" -Quiet))
  Risposte $si; Lancia-Giro
  Esito "al giro dopo gira lo script nuovo, uguale per tutti, coi dati da giro.json" (@(Ricevuti giro)[-1].giro -eq 3 -and @(Ricevuti giro)[-1].sede -eq '1') "$(@(Ricevuti giro)[-1].giro)"

  Write-Host "----- mai indietro e release non valide -----"
  $nS = @(Scaricati).Count
  foreach ($bad in @(@{ release = "giro-v2"; sha256 = $sha2 }, @{ release = "giro-v9;calc"; sha256 = $sha2 }, @{ release = "../giro-v9"; sha256 = $sha2 })) {
    $x = $si.Clone(); $x["giro"] = @{ ok = $true; script = $bad }; Risposte $x; Lancia-Giro
  }
  Esito "versione piu' vecchia o nome strano: niente scaricato, script uguale" (@(Scaricati).Count -eq $nS -and (Get-FileHash "$giroDir\giro.ps1").Hash -eq $sha2)
}
"giro-rustdesk" {
  # lavoro 83: PC con RustDesk (MSI dei clienti) e il controllo giornaliero. Anche se la console mandasse una release del
  # programma col logo, il PC resta su RustDesk (il passaggio lo fanno solo comando e MSI, Decisione 71)
  $x = $si.Clone(); $x["registra"] = @{ ok = $true; segreto = "segretofintodiprova12345"; giro = $true; giro_script = [IO.File]::ReadAllText("$PWD\prove\giro.ps1") }; Risposte $x
  $f = File-Msi "Fastmedia-Assistenza.msi" "$a.msi"
  Esito "MSI 3.0.7 dei clienti (RustDesk) col controllo giornaliero: uscita 0" ((Msi "/i `"$f`"") -eq 0 -and (Test-Path $rd) -and (Giro-Info) -match 'giro\.ps1')
  Aspetta-Giro; $id = Id $rd
  Risposta-Giro @{ release = $pacchetti.marchio.release; sha256 = $FM4_SHA }; Lancia-Giro
  $r = @(Ricevuti giro)
  Esito "manda programma RustDesk, senza release" ($r.Count -ge 2 -and $r[-1].programma -eq 'RustDesk' -and -not $r[-1].release -and $r[-1].id -eq $id) "$($r[-1].programma) $($r[-1].release)"
  Esito "resta RustDesk: niente scaricato, niente FastmediaAssistenza, nessun esito" (-not (Test-Path $fm) -and -not (Get-Service FastmediaAssistenza -EA SilentlyContinue) -and -not @(Esiti-Giro).Count -and (Id $rd) -eq $id -and (Servizio RustDesk) -eq "Running" -and (Select-String -Path $giroLog -SimpleMatch "dati mandati (RustDesk" -Quiet))
}
"marchio-ripiego-giro" {
  # 3.0.10 (lavoro 92, Decisione 101): PC ripiegato su RustDesk dal controllo giornaliero; causa tolta (servizio riparato, come la regola
  # Kaspersky) e MSI col marchio riaperto -> FastmediaAssistenza riattivato e usato con lo stesso ID, RustDesk fermo (la 3.0.9 lo lasciava
  # disattivato: PC senza programma acceso fino al giro dopo)
  $id = RustDesk-Di-Prima $n.chiaveA
  $f = File-Msi "Fastmedia-Assistenza-marchio.msi" "$a.msi"
  Esito "passaggio a FastmediaAssistenza: uscita 0, RustDesk fermo" ((Msi "/i `"$f`"") -eq 0 -and (Fermo-Rd) -and (Servizio FastmediaAssistenza) -eq "Running" -and (Id $fm) -eq $id) (Stato-Rd)
  $bin = (Get-CimInstance Win32_Service -Filter "Name='FastmediaAssistenza'").PathName
  foreach ($giro2 in @($false, $true)) {
    $cosa = $(if ($giro2) { "senza il file del segno (PC ripiegati da giro-v2)" } else { "col segno del ripiego (giro-v3)" })
    Write-Host "----- $cosa -----"
    Ripiego-Del-Giro $id
    Percorso-Fm $bin
    if ($giro2) { Remove-Item $segnoRip -Force }
    Remove-Item ricevuti.jsonl -EA SilentlyContinue
    $u = Msi "/i `"$f`""
    Esito "$($cosa): uscita 0, FastmediaAssistenza riattivato (Running/Automatic) con lo stesso ID" ($u -eq 0 -and (Servizio FastmediaAssistenza) -eq "Running" -and "$((Get-Service FastmediaAssistenza).StartType)" -eq "Automatic" -and (Id $fm) -eq $id) "$u | $(Stato-Fm)"
    Esito "$($cosa): RustDesk fermo e disattivato, senza vassoio, segno del passaggio con data e ID" ((Fermo-Rd) -and (Segno-Fermo $id)) (Stato-Rd)
    Esito "$($cosa): segno del ripiego tolto" (-not (Test-Path $segnoRip)) (Stato-Fm)
    $r = @(Ricevuti registra); $e = @(Ricevuti esito)
    Esito "$($cosa): registrato una volta con FastmediaAssistenza, lo stesso ID e una password di 20 caratteri, nessuna riga in console" ($r.Count -eq 1 -and $r[0].programma -eq 'FastmediaAssistenza' -and $r[0].id -eq $id -and $r[0].password.Length -eq 20 -and -not $e.Count) "$($r.Count) $($r | % programma) $($e | ConvertTo-Json -Compress)"
    Esito "$($cosa): nel registro «FastmediaAssistenza era fermo e disattivato»" (Select-String -Path $log -SimpleMatch "FastmediaAssistenza era fermo e disattivato" -Quiet)
    Esito "$($cosa): un solo collegamento, apre FastmediaAssistenza" (Uno-Solo $fm) (Testo-Collegamenti)
  }
}
"marchio-ripiego-non-parte" {
  # 3.0.10: come sopra ma FastmediaAssistenza non parte nemmeno riattivato -> si resta su RustDesk acceso, FastmediaAssistenza di nuovo
  # fermo e disattivato, registrato con RustDesk, riga in console (mai il PC senza programma, mai due accesi con lo stesso ID)
  $id = RustDesk-Di-Prima $n.chiaveA
  $f = File-Msi "Fastmedia-Assistenza-marchio.msi" "$a.msi"
  Esito "passaggio a FastmediaAssistenza: uscita 0, RustDesk fermo" ((Msi "/i `"$f`"") -eq 0 -and (Fermo-Rd) -and (Servizio FastmediaAssistenza) -eq "Running" -and (Id $fm) -eq $id) (Stato-Rd)
  Ripiego-Del-Giro $id
  Remove-Item ricevuti.jsonl -EA SilentlyContinue
  $u = Msi "/i `"$f`""
  Esito "uscita 0 (resta RustDesk ufficiale)" ($u -eq 0) $u
  Esito "RustDesk acceso (Running/Automatic), stesso ID, collegato alla sede, col vassoio" ((Servizio RustDesk) -eq "Running" -and "$((Get-Service RustDesk).StartType)" -eq "Automatic" -and (Id $rd) -eq $id -and (Chiave RustDesk) -eq $n.chiaveA -and (Test-Path $vassoio)) (Stato-Rd)
  Esito "FastmediaAssistenza ancora installato ma di nuovo fermo e disattivato, nessun processo" ((Test-Path $fm) -and (Servizio FastmediaAssistenza) -eq "Stopped" -and "$((Get-Service FastmediaAssistenza).StartType)" -eq "Disabled" -and -not @(Get-Process FastmediaAssistenza -EA SilentlyContinue).Count) (Stato-Fm)
  Esito "segno del ripiego ancora li' (il controllo giornaliero resta su RustDesk)" (Test-Path $segnoRip)
  $r = @(Ricevuti registra); $e = @(Ricevuti esito)
  Esito "registrato una volta con RustDesk, lo stesso ID e una password di 20 caratteri" ($r.Count -eq 1 -and $r[0].programma -eq 'RustDesk' -and $r[0].id -eq $id -and $r[0].password.Length -eq 20) "$($r.Count) $($r | % programma)"
  Esito "alla console una riga «da msi» col motivo «non parte»" ($e.Count -eq 1 -and $e[0].da -eq 'msi' -and $e[0].motivo -match 'non parte') ($e | ConvertTo-Json -Compress)
  Esito "un solo collegamento, apre RustDesk" (Uno-Solo $rd) (Testo-Collegamenti)
}
"tecnico-pc" { Prova-Tecnico $rd "Fastmedia-RustDesk-Tecnici.msi" "Fastmedia-Assistenza.msi" RustDesk }
"tecnico-pc-marchio" { Prova-Tecnico $fm "Fastmedia-Tecnici-marchio.msi" "Fastmedia-Assistenza-marchio.msi" FastmediaAssistenza }
default { throw "caso sconosciuto" }
}
Stop-Process -Id $console.Id -Force -EA SilentlyContinue
if ($errori.Count) { Write-Host "ERRORI: $($errori -join '; ')"; Select-String -Path msi.log -Pattern 'FmInstalla|valore restituito 3|return value 3|1722' | Select-Object -First 12 | ForEach-Object { Write-Host $_.Line }; exit 1 } else { Write-Host "TUTTO OK" }
