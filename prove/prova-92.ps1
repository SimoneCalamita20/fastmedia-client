# Lavoro 92 della console (Decisione 101): prova su Windows del controllo giornaliero giro-v4. Un PC con RustDesk e FastmediaAssistenza
# tutti e due accesi con lo stesso ID e senza segno del ripiego (stato lasciato da giro-v2, giro 50258347133) -> giro-v4 ferma e disattiva
# RustDesk come dopo un passaggio e tiene FastmediaAssistenza. Copia di prova-91.ps1 (stessi casi del giro dei lavori 90 e 91 con lo script
# nuovo) piu' il caso nuovo. File generati dalla console di prova del ramo lavoro-92-... (lavori/92-prove/comando-per-windows.py, dati
# inventati: server sede92.prova.invalid, console http://localhost:8800 = prove/console-92.py qui, codice inventato):
# prove/comando-92/comando.ps1 (codice di main), prove/comando-92/giro.ps1 (giro-v4, uguale a quello che pubblichera'
# deploy/pubblica-giro.sh). prove/comando-90/giro.ps1 e prove/comando-91/giro.ps1: giro-v2 e giro-v3 (release vere), per creare lo stato
# e per il controllo. Non sono release.
#   giro-due-accesi     comando normale; servizio di FastmediaAssistenza rotto; giro-v2 -> ripiego su RustDesk; giro-v2 con l'aggiornamento
#                       di FastmediaAssistenza proposto -> tutti e due accesi (stato del giro 50258347133); giro-v4 -> RustDesk fermo e
#                       disattivato, FastmediaAssistenza acceso, segno del passaggio; giro dopo -> niente; giorno dopo -> RustDesk tolto
#   giro-due-accesi-v3  lo stesso con giro-v3 al posto di giro-v4: deve FALLIRE (prova che il caso vede il difetto)
#   giro-non-parte, normale, giro-antivirus, giro-senza-rustdesk, giro-aggiornamento: come in prova-91.ps1, con lo script giro-v4
# --- testo di prova-91.ps1 ---
#   Lavoro 91 della console: prova su Windows del controllo giornaliero giro-v3. Dopo un ripiego del giro con FastmediaAssistenza
#   installato ma che non parte, RustDesk resta il programma del PC: il giro dopo non aggiorna e non riaccende FastmediaAssistenza e
#   alla console dice RustDesk; rilanciando il comando si torna a FastmediaAssistenza con lo stesso ID. Copia di prova-90.ps1 (stessi
#   casi del giro del lavoro 90 con lo script nuovo) piu' il caso nuovo. File generati dalla console di prova del ramo
#   lavoro-91-... (lavori/91-prove/comando-per-windows.py, dati inventati: server sede91.prova.invalid, console http://localhost:8800 =
#   prove/console-92.py qui, codice inventato): prove/comando-92/comando.ps1 (codice di main), prove/comando-91/giro.ps1 (giro-v3,
#   uguale a quello che pubblichera' deploy/pubblica-giro.sh). Non sono release.
#     giro-non-parte      comando normale; servizio di FastmediaAssistenza rotto (programma ancora li', stesso ID); giro -> RustDesk
#                         riacceso, FastmediaAssistenza disattivato, segno del ripiego; giro dopo con l'aggiornamento di FastmediaAssistenza
#                         proposto -> niente aggiornamento, FastmediaAssistenza fermo, RustDesk acceso, alla console RustDesk; lo stesso
#                         senza il segno (PC passati a RustDesk da giro-v2) e con FastmediaAssistenza rimesso automatico; servizio
#                         riparato e comando rilanciato -> FastmediaAssistenza con lo stesso ID, RustDesk fermo; giro -> FastmediaAssistenza
#     giro-non-parte-v2   lo stesso con lo script giro-v2 (lavoro 90): deve FALLIRE (prova che il caso vede il difetto)
#     normale, giro-antivirus, giro-senza-rustdesk, giro-aggiornamento: come in prova-90.ps1, con lo script giro-v3
# --- testo di prova-90.ps1 ---
#   Lavoro 90 della console (Decisione 99): prova su Windows di comando, controllo giornaliero (giro) e MSI per server col ripiego su
#   RustDesk ufficiale e con RustDesk lasciato fermo (non piu' disinstallato) al passaggio a FastmediaAssistenza.
#   File generati dalla console di prova del ramo lavoro-90-... (lavori/90-prove/msi-per-windows.py, dati inventati: server
#   sede90.prova.invalid, console http://localhost:8800 = prove/console-92.py qui, codice inventato): prove/comando-92/comando.ps1,
#   prove/comando-91/giro.ps1 (script uguale per tutti, giro-v2), prove/msi-90/riserva-accesso.msi. Non sono release.
#   Finto antivirus: sposta FastmediaAssistenza.exe in C:\quarantena (come Kaspersky il 17/12/2026).
#     normale             RustDesk -> comando: FastmediaAssistenza, RustDesk fermo e disattivato, segno con data; comando rilanciato
#                         (RustDesk resta fermo, data uguale); giro subito (RustDesk resta); giro col segno di 25 ore fa (RustDesk tolto)
#     antivirus           antivirus durante il comando -> RustDesk ufficiale acceso (come lavoro 89)
#     antivirus-password  antivirus alla prima «--password» -> RustDesk ufficiale acceso (come lavoro 89)
#     giro-antivirus      comando normale, poi l'antivirus toglie FastmediaAssistenza; giro -> RustDesk riacceso, stesso ID, password alla console
#     giro-senza-rustdesk comando normale, giro del giorno dopo (RustDesk tolto), poi antivirus; giro -> RustDesk installato dal sito ufficiale
#     giro-aggiornamento  comando normale, giro che aggiorna FastmediaAssistenza e l'antivirus lo toglie dopo l'aggiornamento -> RustDesk
#     id-diverso          durante il comando FastmediaAssistenza si ritrova un altro ID -> RustDesk rimesso, riga alla console, niente registrazione
#     msi-normale         RustDesk -> MSI per server con accesso diretto: FastmediaAssistenza, RustDesk fermo, registrazione
#     msi-antivirus       come msi-normale con l'antivirus -> RustDesk ufficiale acceso, riga da «msi», registrazione con RustDesk
$ErrorActionPreference = "Stop"; $ProgressPreference = "SilentlyContinue"
$errori = @()
function Esito($nome, $ok, $extra = "") { if ($ok) { Write-Host "PASSA    $nome" } else { Write-Host "FALLISCE $nome  [$extra]"; $script:errori += $nome } }
$rdExe = Join-Path $env:ProgramFiles "RustDesk\rustdesk.exe"; $fmExe = Join-Path $env:ProgramFiles "FastmediaAssistenza\FastmediaAssistenza.exe"
$segno = "$env:ProgramData\Fastmedia\rustdesk-fermo.txt"
$vassoio = "$env:ProgramData\Microsoft\Windows\Start Menu\Programs\Startup\RustDesk Tray.lnk"
$giroDir = "$env:windir\System32\config\systemprofile\AppData\Local\Fastmedia"
function Leggi-Id($exe) { for ($i = 0; $i -lt 20; $i++) { if (Test-Path $exe) { $id = ((& $exe --get-id | Out-String).Trim()) -replace '[^0-9]', ''; if ($id) { return $id } }; Start-Sleep 2 }; return "" }
function Righe { @(Get-Content ricevuti.jsonl -ErrorAction SilentlyContinue | ForEach-Object { $_ | ConvertFrom-Json }) }
function Stato($n) { $s = Get-Service $n -EA SilentlyContinue; if ($s) { "$($s.Status)/$($s.StartType)" } else { "assente" } }
function Mostra($t) { Write-Host "STATO $($t): RustDesk $(Stato RustDesk) (programma $(Test-Path $rdExe)), FastmediaAssistenza $(Stato FastmediaAssistenza) (programma $(Test-Path $fmExe)), segno '$(Get-Content $segno -Raw -EA SilentlyContinue)', vassoio RustDesk $(Test-Path $vassoio)" }
function ComeSystem($nome, $testo) {
  # come Atera e l'attivita' pianificata: PowerShell come SYSTEM
  Set-Content lancia.ps1 "Set-Location '$PWD'; & { $testo } *>&1 | ForEach-Object { `"`$_`" } | Set-Content '$PWD\uscita.txt'"
  Remove-Item uscita.txt -EA SilentlyContinue
  $x = New-ScheduledTaskAction -Execute powershell.exe -Argument "-NoProfile -NonInteractive -ExecutionPolicy Bypass -File `"$PWD\lancia.ps1`""
  Register-ScheduledTask -TaskName prova92 -Action $x -User SYSTEM -RunLevel Highest -Force | Out-Null; Start-ScheduledTask prova92
  Start-Sleep 2
  for ($i = 0; $i -lt 400; $i++) { if ((Get-ScheduledTask prova92).State -eq "Ready") { break }; Start-Sleep 3 }
  $o = @(Get-Content uscita.txt -EA SilentlyContinue)
  Write-Host "===== $nome (SYSTEM) -> $((Get-ScheduledTaskInfo prova92).LastTaskResult) ====="; $o | ForEach-Object { Write-Host "  | $_" }
  return ($o -join "`n")
}
function Comando { ComeSystem "comando" "Invoke-Expression ([IO.File]::ReadAllText('$PWD\prove\comando-92\comando.ps1'))" }
function Giro {
  # lo script uguale per tutti legge console e numero del server da giro.json (come dopo l'aggiornamento a giro-v2)
  Remove-Item "$giroDir\giro.log" -EA SilentlyContinue
  # pc-id.txt: lo scrive il comando quando la console accende il controllo giornaliero (qui la finta console non lo accende)
  $o = ComeSystem "giro" "[IO.File]::WriteAllText('$giroDir\giro.json', '{`"master`":`"http://localhost:8800`",`"sede`":`"1`"}'); [IO.File]::WriteAllText('$giroDir\pc-id.txt', '$script:idVecchio'); & '$script:giroPs'"
  $l = @(Get-Content "$giroDir\giro.log" -EA SilentlyContinue); $l | ForEach-Object { Write-Host "  giro.log | $_" }
  return ($l -join "`n")
}
function Antivirus($modo = "subito") {
  # subito: appena c'e' FastmediaAssistenza.exe col suo servizio; password: alla prima «--password»; aggiornamento: dopo un
  # «--silent-install» di FastmediaAssistenza finito (aggiornamento del giro). Ferma il servizio, chiude i processi, sposta il file
  Start-Job -ArgumentList $fmExe, "$PWD\antivirus.txt", $modo { param($fm, $reg, $modo)
    $q = "C:\quarantena"; New-Item -ItemType Directory -Force $q | Out-Null; $fine = (Get-Date).AddMinutes(40); $visto = $false
    function Togli($perche) {
      Stop-Service FastmediaAssistenza -Force -NoWait -EA SilentlyContinue
      & taskkill.exe /F /IM FastmediaAssistenza.exe 2>&1 | Out-Null
      try { Move-Item -LiteralPath $fm -Destination (Join-Path $q "$([guid]::NewGuid().ToString('N')).exe") -Force; Add-Content $reg "tolto $perche $(Get-Date -Format HH:mm:ss.fff)" } catch { Add-Content $reg "non tolto: $($_.Exception.Message)" }
    }
    while ((Get-Date) -lt $fine) {
      if ($modo -eq "password") {
        # filtro nella query e niente pausa: il «--password» dura meno di un secondo (giro 50117018450: non visto)
        if ((Test-Path $fm) -and @(Get-CimInstance Win32_Process -Filter "Name='FastmediaAssistenza.exe' AND CommandLine LIKE '%--password%'" -EA SilentlyContinue).Count) { Togli "alla password" }
        continue
      } elseif ($modo -eq "aggiornamento") {
        $si = @(Get-CimInstance Win32_Process -Filter "Name LIKE 'FastmediaAssistenza%'" -EA SilentlyContinue | Where-Object { "$($_.CommandLine)" -match '--silent-install' }).Count
        if ($si) { if (-not $visto) { Add-Content $reg "visto --silent-install $(Get-Date -Format HH:mm:ss.fff)" }; $visto = $true }
        elseif ($visto -and (Test-Path $fm)) { Start-Sleep 1; Togli "dopo l'aggiornamento" }
      } elseif ((Test-Path $fm) -and (Get-Service FastmediaAssistenza -EA SilentlyContinue)) { Start-Sleep 2; Togli "subito" }
      Start-Sleep -Milliseconds 200
    }
  }
}
function AltroId {
  # id-diverso: appena c'e' la configurazione del servizio di FastmediaAssistenza ci si scrive un altro ID (inventato)
  Start-Job -ArgumentList "$PWD\altroid.txt" { param($reg)
    $f = "$env:windir\ServiceProfiles\LocalService\AppData\Roaming\FastmediaAssistenza\config\FastmediaAssistenza.toml"; $fine = (Get-Date).AddMinutes(30)
    while ((Get-Date) -lt $fine) {
      try {
        if (Test-Path $f) {
          $t = [IO.File]::ReadAllText($f)
          if ($t -notmatch "(?m)^id = '123454321'") {
            $n = (($t -split "`r?`n") | Where-Object { $_ -notmatch '^\s*(enc_)?id\s*=' }) -join "`n"
            [IO.File]::WriteAllText($f, "id = '123454321'`n" + $n); Add-Content $reg "ID cambiato $(Get-Date -Format HH:mm:ss.fff)"
          }
        }
      } catch {}
      Start-Sleep -Milliseconds 300
    }
  }
}
function Installa-RustDesk {
  $rd = Join-Path $env:TEMP "rustdesk-1.5.5.exe"
  Invoke-WebRequest "https://github.com/rustdesk/rustdesk/releases/download/1.5.5/rustdesk-1.5.5-x86_64.exe" -OutFile $rd -UseBasicParsing
  $p = Start-Process -FilePath $rd -ArgumentList "--silent-install" -PassThru
  for ($i = 0; $i -lt 90; $i++) { Start-Sleep 2; if ($p.HasExited -and (Test-Path $rdExe) -and (Get-Service RustDesk -EA SilentlyContinue) -and -not @(Get-CimInstance Win32_Process | Where-Object { "$($_.CommandLine)" -match '--silent-install' }).Count) { break } }
  Start-Sleep 5
  return (Leggi-Id $rdExe)
}
function PwSalvata($app) {
  $f = "$env:windir\ServiceProfiles\LocalService\AppData\Roaming\$app\config\$app.toml"
  if (-not (Test-Path $f)) { return $false }
  return [bool](Get-Content $f | Where-Object { $_ -match "^\s*password\s*=\s*'[^']+'" })
}
function Collegamento($n) { try { (New-Object -ComObject WScript.Shell).CreateShortcut("$env:PUBLIC\Desktop\$n.lnk").TargetPath } catch { "" } }
function Msi {
  $p = Start-Process msiexec.exe -ArgumentList "/i `"$PWD\prove\msi-90\riserva-accesso.msi`" /qn /l*v `"$PWD\msi.log`"" -PassThru -Wait
  Write-Host "===== MSI per server -> $($p.ExitCode) ====="
  Get-Content "$env:windir\Temp\fastmedia-rustdesk.log" -EA SilentlyContinue | ForEach-Object { Write-Host "  msi | $_" }
  return $p.ExitCode
}
# RustDesk fermo apposta: servizio fermo e disattivato, programma ancora li', niente vassoio all'avvio, segno con data e ID
function Parcheggiato($idVecchio) {
  $t = "$(Get-Content $segno -Raw -EA SilentlyContinue)"
  Esito "RustDesk resta installato ma fermo e disattivato" ((Test-Path $rdExe) -and (Stato RustDesk) -eq "Stopped/Disabled") (Stato RustDesk)
  Esito "nessun processo rustdesk.exe acceso" (-not @(Get-Process rustdesk -EA SilentlyContinue).Count)
  Esito "niente «RustDesk Tray» in Esecuzione automatica" (-not (Test-Path $vassoio))
  Esito "segno del passaggio con data UTC e ID" ($t -match "^\d{4}-\d\d-\d\dT\d\d:\d\d:\d\dZ $idVecchio") $t
  Esito "collegamento «Assistenza Fastmedia» verso FastmediaAssistenza, niente RustDesk.lnk" ((Collegamento "Assistenza Fastmedia") -eq $fmExe -and -not (Test-Path "$env:PUBLIC\Desktop\RustDesk.lnk")) (Collegamento "Assistenza Fastmedia")
}
function Riacceso($idVecchio, $cosa) {
  Esito "$($cosa): RustDesk ufficiale acceso (Running/Automatic)" ((Test-Path $rdExe) -and (Stato RustDesk) -eq "Running/Automatic") (Stato RustDesk)
  $id = Leggi-Id $rdExe
  Esito "$($cosa): RustDesk con lo stesso ID di prima" ($id -eq $idVecchio) "$idVecchio -> $id"
  Esito "$($cosa): RustDesk collegato al server di prova" ((Get-Content "$env:windir\ServiceProfiles\LocalService\AppData\Roaming\RustDesk\config\RustDesk2.toml" -Raw -EA SilentlyContinue) -match 'sede92\.prova\.invalid')
  Esito "$($cosa): password salvata da RustDesk" (PwSalvata "RustDesk")
  Esito "$($cosa): FastmediaAssistenza non gira" ((Stato FastmediaAssistenza) -notlike "Running*") (Stato FastmediaAssistenza)
  Esito "$($cosa): «RustDesk Tray» in Esecuzione automatica" (Test-Path $vassoio)
  Esito "$($cosa): segno del passaggio tolto" (-not (Test-Path $segno))
  Esito "$($cosa): collegamento «Assistenza Fastmedia» verso RustDesk" ((Collegamento "Assistenza Fastmedia") -eq $rdExe) (Collegamento "Assistenza Fastmedia")
}

# il comando arriva da una console di prova (programma finto): qui l'impronta vera della release v1.5.5-fm4
$t = [IO.File]::ReadAllText((Resolve-Path prove/comando-92/comando.ps1))
Esito "comando col lavoro 90 e l'impronta vera" ($t -match 'function Fm-Parcheggia' -and $t -match [regex]::Escape($env:SHA_FM.ToUpper()))
$giroV2 = "$PWD\prove\comando-90\giro.ps1"; $giroV3 = "$PWD\prove\comando-91\giro.ps1"; $giroV4 = "$PWD\prove\comando-92\giro.ps1"
Esito "giro-v2 e giro-v3 delle release vere (837d0d18..., 97647e37...)" ((Get-FileHash $giroV2 -Algorithm SHA256).Hash.ToLower() -eq '837d0d180359cb925af0b579ca4bdbeef548ba73962533551d092f945c5c55dc' -and (Get-FileHash $giroV3 -Algorithm SHA256).Hash.ToLower() -eq '97647e37a2748b0f619194c159c48f367b855ce8ec3b8d324dde1fa50f8db1fa')
$giroFinale = $(if ($env:CASO -eq "giro-due-accesi-v3") { $giroV3 } else { $giroV4 })
$giroPs = $giroFinale
Esito "script del giro: $(if ($env:CASO -eq 'giro-due-accesi-v3') { 'giro-v3 (controllo: deve fallire)' } else { 'giro-v4' }), sha256 $((Get-FileHash $giroPs -Algorithm SHA256).Hash.ToLower())" ((Get-Content -Raw $giroPs) -match $(if ($env:CASO -eq "giro-due-accesi-v3") { '\$giroVer = 3' } else { '\$giroVer = 4' }))
Remove-Item ricevuti.jsonl, antivirus.txt, giro-risposta.json -ErrorAction SilentlyContinue
$console = Start-Process -FilePath python -ArgumentList "prove/console-92.py" -PassThru -NoNewWindow
Start-Sleep 3
$caso = $env:CASO
$v2 = $false
$v3 = $caso -eq "giro-due-accesi-v3"; if ($v3) { $caso = "giro-due-accesi" }
$idVecchio = Installa-RustDesk
Esito "RustDesk ufficiale 1.5.5 installato (ID $idVecchio)" ($idVecchio.Length -ge 8) $idVecchio
Esito "RustDesk 1.5.5 mette «RustDesk Tray» in Esecuzione automatica" (Test-Path $vassoio)
$av = $null; $exitMsi = $null

if ($caso -like "msi-*") {
  if ($caso -eq "msi-antivirus") { $av = Antivirus }
  $exitMsi = Msi
} elseif ($caso -eq "id-diverso") {
  $av = AltroId
  $o = Comando
} else {
  if ($caso -eq "antivirus") { $av = Antivirus }
  if ($caso -eq "antivirus-password") { $av = Antivirus "password" }
  $o = Comando
}
if ($av -and $caso -notlike "giro-*") { Start-Sleep 5; Stop-Job $av -EA SilentlyContinue; Get-Content antivirus.txt, altroid.txt -EA SilentlyContinue | ForEach-Object { Write-Host "  antivirus: $_" } }
Start-Sleep 8
Mostra "dopo il primo passo"
$reg = @(Righe | Where-Object { $_.path -like '*/registra' }); $es = @(Righe | Where-Object { $_.path -like '*/esito' })
Write-Host "console: $(Righe | ConvertTo-Json -Compress)"

if ($caso -in "normale", "giro-antivirus", "giro-senza-rustdesk", "giro-aggiornamento", "giro-non-parte", "giro-due-accesi", "msi-normale") {
  if ($caso -eq "msi-normale") { Esito "MSI: uscita 0" ($exitMsi -eq 0) $exitMsi }
  Esito "FastmediaAssistenza installato e attivo" ((Test-Path $fmExe) -and (Stato FastmediaAssistenza) -eq "Running/Automatic") (Stato FastmediaAssistenza)
  $idFm = Leggi-Id $fmExe
  Esito "FastmediaAssistenza con lo stesso ID di RustDesk" ($idFm -eq $idVecchio) "$idVecchio -> $idFm"
  Parcheggiato $idVecchio
  Esito "console: una registrazione con l'ID e una password di 20 caratteri" ($reg.Count -eq 1 -and $reg[0].id -eq $idVecchio -and $reg[0].password_lunga -eq 20) ($reg | ConvertTo-Json -Compress)
  Esito "console: nessuna installazione non riuscita" (-not $es.Count) ($es | ConvertTo-Json -Compress)
}

if ($caso -eq "normale") {
  $data1 = "$(Get-Content $segno -Raw)"
  Remove-Item ricevuti.jsonl -EA SilentlyContinue
  $o2 = Comando; Start-Sleep 8; Mostra "dopo il comando rilanciato"
  $reg2 = @(Righe | Where-Object { $_.path -like '*/registra' })
  Esito "rilanciato: RustDesk resta fermo e disattivato, non se ne legge l'ID" ((Stato RustDesk) -eq "Stopped/Disabled" -and $o2 -match "RustDesk resta fermo e disattivato: c'e' FastmediaAssistenza") (Stato RustDesk)
  Esito "rilanciato: data del segno uguale (non si sposta in avanti)" ("$(Get-Content $segno -Raw)" -eq $data1) "$data1 / $(Get-Content $segno -Raw)"
  Esito "rilanciato: FastmediaAssistenza attivo, registrato di nuovo con lo stesso ID" ((Stato FastmediaAssistenza) -eq "Running/Automatic" -and $reg2.Count -eq 1 -and $reg2[0].id -eq $idVecchio -and $reg2[0].password_lunga -eq 20) ($reg2 | ConvertTo-Json -Compress)
  Esito "rilanciato: nessuna installazione non riuscita, nessun ripiego" (-not @(Righe | Where-Object { $_.path -like '*/esito' }).Count -and $o2 -notmatch 'al posto di FastmediaAssistenza')
  Remove-Item ricevuti.jsonl -EA SilentlyContinue
  $g = Giro; Mostra "dopo il giro subito"
  $gr = @(Righe | Where-Object { $_.path -like '*/giro' })
  Esito "giro subito: RustDesk resta (si toglie dal giorno dopo)" ((Test-Path $rdExe) -and (Stato RustDesk) -eq "Stopped/Disabled" -and $g -match 'si toglie dal giorno dopo') (Stato RustDesk)
  Esito "giro subito: alla console FastmediaAssistenza con l'ID giusto, niente ripiego" ($gr.Count -eq 1 -and $gr[0].programma -eq 'FastmediaAssistenza' -and $gr[0].id -eq $idVecchio -and -not $gr[0].ripiego_motivo) ($gr | ConvertTo-Json -Compress)
  # il giorno dopo: la data del segno 25 ore indietro
  [IO.File]::WriteAllText($segno, "$((Get-Date).ToUniversalTime().AddHours(-25).ToString('yyyy-MM-ddTHH:mm:ssZ')) $idVecchio")
  Remove-Item ricevuti.jsonl -EA SilentlyContinue
  $g = Giro; Mostra "dopo il giro del giorno dopo"
  Esito "giro del giorno dopo: RustDesk tolto (programma e servizio), segno tolto" (-not (Test-Path $rdExe) -and -not (Get-Service RustDesk -EA SilentlyContinue) -and -not (Test-Path $segno) -and $g -match 'RustDesk tolto') (Stato RustDesk)
  Esito "giro del giorno dopo: FastmediaAssistenza attivo con lo stesso ID" ((Stato FastmediaAssistenza) -eq "Running/Automatic" -and (Leggi-Id $fmExe) -eq $idVecchio)
  Esito "giro del giorno dopo: collegamento «Assistenza Fastmedia» ancora verso FastmediaAssistenza" ((Collegamento "Assistenza Fastmedia") -eq $fmExe)
  $g = Giro
  Esito "giro dopo ancora: niente da togliere, nessun ripiego" ($g -notmatch 'ripiego' -and (Stato FastmediaAssistenza) -eq "Running/Automatic")
}

if ($caso -eq "giro-non-parte") {
  # FastmediaAssistenza installato ma il suo servizio non parte (percorso rotto): il programma resta e risponde con lo stesso ID
  $segnoRip = "$env:ProgramData\Fastmedia\ripiego-rustdesk.txt"
  $relFile = "$env:ProgramData\Fastmedia\programma-release.txt"; $relPrima = "$(Get-Content $relFile -Raw -EA SilentlyContinue)"
  $bin = (Get-CimInstance Win32_Service -Filter "Name='FastmediaAssistenza'").PathName
  Write-Host "servizio di FastmediaAssistenza: $bin; release '$relPrima'"
  Stop-Service FastmediaAssistenza -Force
  function Percorso($pp) { $r = Invoke-CimMethod -InputObject (Get-CimInstance Win32_Service -Filter "Name='FastmediaAssistenza'") -MethodName Change -Arguments @{ PathName = $pp }; Write-Host "percorso del servizio -> $pp (esito $($r.ReturnValue))" }
  Percorso "C:\non-esiste\FastmediaAssistenza.exe --service"
  Start-Service FastmediaAssistenza -EA SilentlyContinue; Start-Sleep 3
  Esito "servizio di FastmediaAssistenza rotto (non parte), programma ancora li' con lo stesso ID" ((Test-Path $fmExe) -and (Leggi-Id $fmExe) -eq $idVecchio -and (Get-Service FastmediaAssistenza).Status -ne 'Running') (Stato FastmediaAssistenza)
  Remove-Item ricevuti.jsonl -EA SilentlyContinue
  $g = Giro; Mostra "dopo il giro col servizio rotto"
  Riacceso $idVecchio "giro"
  Esito "giro: FastmediaAssistenza resta installato, servizio fermo e disattivato" ((Test-Path $fmExe) -and (Stato FastmediaAssistenza) -eq "Stopped/Disabled") (Stato FastmediaAssistenza)
  $gr = @(Righe | Where-Object { $_.path -like '*/giro' -and $_.ripiego_motivo })
  Esito "giro: alla console il ripiego («non parte») e una password di 20 caratteri" ($gr.Count -eq 1 -and $gr[0].ripiego_motivo -match 'servizio di FastmediaAssistenza non parte' -and $gr[0].ripiego_password_lunga -eq 20 -and $gr[0].id -eq $idVecchio) ($gr | ConvertTo-Json -Compress)
  if (-not $v2) { Esito "giro: segno del ripiego con la data" ("$(Get-Content $segnoRip -Raw -EA SilentlyContinue)" -match '^\d{4}-\d\d-\d\dT\d\d:\d\d:\d\dZ$') "$(Get-Content $segnoRip -Raw -EA SilentlyContinue)" }
  # il giro dopo: la console propone l'aggiornamento di FastmediaAssistenza (il PC risulta con la fm3)
  [IO.File]::WriteAllText($relFile, "v1.5.5-fm3")
  Set-Content giro-risposta.json "{`"marchio`":{`"release`":`"v1.5.5-fm4`",`"sha256`":`"$($env:SHA_FM)`"}}"
  function DopoRipiego($quale) {
    Remove-Item ricevuti.jsonl -EA SilentlyContinue
    $g = Giro; Start-Sleep 5; Mostra "dopo il giro $quale"
    $gr = @(Righe | Where-Object { $_.path -like '*/giro' })
    Esito "giro $($quale): FastmediaAssistenza non aggiornato e non riacceso" ($g -notmatch 'installo FastmediaAssistenza' -and $g -notmatch 'aggiornamento di FastmediaAssistenza' -and (Stato FastmediaAssistenza) -eq "Stopped/Disabled" -and -not @(Get-Process FastmediaAssistenza -EA SilentlyContinue).Count) "$(Stato FastmediaAssistenza)"
    Esito "giro $($quale): RustDesk resta acceso con lo stesso ID" ((Stato RustDesk) -eq "Running/Automatic" -and (Leggi-Id $rdExe) -eq $idVecchio) (Stato RustDesk)
    Esito "giro $($quale): alla console una riga RustDesk, senza release, senza ripiego e senza esito" ($gr.Count -eq 1 -and $gr[0].programma -eq 'RustDesk' -and -not $gr[0].release -and -not $gr[0].ripiego_motivo -and -not $gr[0].esito -and $gr[0].id -eq $idVecchio) ((Righe) | ConvertTo-Json -Compress)
    Esito "giro $($quale): RustDesk non tolto" ((Test-Path $rdExe) -and $g -notmatch 'RustDesk tolto')
  }
  DopoRipiego "dopo il ripiego, con l'aggiornamento proposto"
  if (-not $v2) {
    Esito "giro: nel registro «RustDesk e' il programma del PC dopo un ripiego»" ((Get-Content "$giroDir\giro.log" -Raw -EA SilentlyContinue) -match "RustDesk e' il programma del PC dopo un ripiego")
    # PC passati a RustDesk da giro-v2: nessun segno, solo il servizio di FastmediaAssistenza disattivato
    Remove-Item $segnoRip -Force
    DopoRipiego "senza il segno (come dopo giro-v2)"
    # segno presente ma FastmediaAssistenza di nuovo automatico (Set-Service non riuscito, per esempio): il giro lo rimette disattivato
    [IO.File]::WriteAllText($segnoRip, "$((Get-Date).ToUniversalTime().ToString('yyyy-MM-ddTHH:mm:ssZ'))")
    Set-Service FastmediaAssistenza -StartupType Automatic
    DopoRipiego "col segno e FastmediaAssistenza automatico"
  }
  # causa tolta (regola dell'antivirus): servizio riparato, release com'era, comando rilanciato -> di nuovo FastmediaAssistenza
  Percorso $bin
  [IO.File]::WriteAllText($relFile, $relPrima.Trim())
  Remove-Item giro-risposta.json, ricevuti.jsonl -EA SilentlyContinue
  $o3 = Comando; Start-Sleep 8; Mostra "dopo il comando rilanciato"
  $reg3 = @(Righe | Where-Object { $_.path -like '*/registra' }); $es3 = @(Righe | Where-Object { $_.path -like '*/esito' })
  Esito "comando rilanciato: FastmediaAssistenza acceso con lo stesso ID" ((Stato FastmediaAssistenza) -eq "Running/Automatic" -and (Leggi-Id $fmExe) -eq $idVecchio) (Stato FastmediaAssistenza)
  Parcheggiato $idVecchio
  Esito "comando rilanciato: una registrazione con l'ID e una password di 20 caratteri, nessuna installazione non riuscita" ($reg3.Count -eq 1 -and $reg3[0].id -eq $idVecchio -and $reg3[0].password_lunga -eq 20 -and -not $es3.Count) ((Righe) | ConvertTo-Json -Compress)
  Remove-Item ricevuti.jsonl -EA SilentlyContinue
  $g = Giro; Mostra "dopo il giro dopo il comando"
  $gr = @(Righe | Where-Object { $_.path -like '*/giro' })
  Esito "giro dopo il comando: alla console FastmediaAssistenza, niente ripiego, RustDesk ancora fermo (si toglie dal giorno dopo)" ($gr.Count -eq 1 -and $gr[0].programma -eq 'FastmediaAssistenza' -and -not $gr[0].ripiego_motivo -and (Stato RustDesk) -eq "Stopped/Disabled" -and (Stato FastmediaAssistenza) -eq "Running/Automatic") ((Righe) | ConvertTo-Json -Compress)
  Esito "giro dopo il comando: segno del ripiego tolto" (-not (Test-Path $segnoRip))
  [IO.File]::WriteAllText($segno, "$((Get-Date).ToUniversalTime().AddHours(-25).ToString('yyyy-MM-ddTHH:mm:ssZ')) $idVecchio")
  $g = Giro; Mostra "dopo il giro del giorno dopo"
  Esito "giro del giorno dopo: RustDesk tolto, FastmediaAssistenza acceso con lo stesso ID" (-not (Test-Path $rdExe) -and -not (Get-Service RustDesk -EA SilentlyContinue) -and (Stato FastmediaAssistenza) -eq "Running/Automatic" -and (Leggi-Id $fmExe) -eq $idVecchio) (Stato RustDesk)
}

if ($caso -eq "giro-due-accesi") {
  # lo stato del giro 50258347133 (lavoro 91), fatto davvero con giro-v2: ripiego col servizio rotto, poi aggiornamento di FastmediaAssistenza
  $segnoRip = "$env:ProgramData\Fastmedia\ripiego-rustdesk.txt"
  $relFile = "$env:ProgramData\Fastmedia\programma-release.txt"
  $bin = (Get-CimInstance Win32_Service -Filter "Name='FastmediaAssistenza'").PathName
  function Percorso($pp) { $r = Invoke-CimMethod -InputObject (Get-CimInstance Win32_Service -Filter "Name='FastmediaAssistenza'") -MethodName Change -Arguments @{ PathName = $pp }; Write-Host "percorso del servizio -> $pp (esito $($r.ReturnValue))" }
  function Collegamenti-Tutti { $sh = New-Object -ComObject WScript.Shell; @(Get-ChildItem "$env:PUBLIC\Desktop", "$env:ProgramData\Microsoft\Windows\Start Menu\Programs" -Filter *.lnk -EA SilentlyContinue | ForEach-Object { "$($_.Name) -> $($sh.CreateShortcut($_.FullName).TargetPath)" }) -join ' | ' }
  Stop-Service FastmediaAssistenza -Force
  Percorso "C:\non-esiste\FastmediaAssistenza.exe --service"
  $giroPs = $giroV2
  $g = Giro; Mostra "dopo giro-v2 col servizio rotto"
  Esito "giro-v2: ripiego su RustDesk (RustDesk Running/Automatic, FastmediaAssistenza Stopped/Disabled)" ((Stato RustDesk) -eq "Running/Automatic" -and (Stato FastmediaAssistenza) -eq "Stopped/Disabled") "$(Stato RustDesk) $(Stato FastmediaAssistenza)"
  # il giro dopo: la console propone l'aggiornamento di FastmediaAssistenza (il PC risulta con la fm3); giro-v2 lo installa e lo riaccende
  # (come nel giro 50258347133 il servizio rotto resta rotto: e' l'installazione dell'aggiornamento che lo rimette)
  [IO.File]::WriteAllText($relFile, "v1.5.5-fm3")
  Set-Content giro-risposta.json "{`"marchio`":{`"release`":`"v1.5.5-fm4`",`"sha256`":`"$($env:SHA_FM)`"}}"
  $g = Giro; Start-Sleep 5; Mostra "dopo giro-v2 con l'aggiornamento"
  Remove-Item giro-risposta.json -EA SilentlyContinue
  Write-Host "collegamenti: $(Collegamenti-Tutti)"
  Esito "stato del giro 50258347133: RustDesk e FastmediaAssistenza tutti e due Running/Automatic, stesso ID, senza segni" ((Stato RustDesk) -eq "Running/Automatic" -and (Stato FastmediaAssistenza) -eq "Running/Automatic" -and (Leggi-Id $rdExe) -eq $idVecchio -and (Leggi-Id $fmExe) -eq $idVecchio -and -not (Test-Path $segnoRip) -and -not (Test-Path $segno)) "$(Stato RustDesk) $(Stato FastmediaAssistenza)"
  # ora lo script di questo lavoro (o giro-v3 per il controllo)
  $giroPs = $giroFinale
  Remove-Item ricevuti.jsonl -EA SilentlyContinue
  $g = Giro; Start-Sleep 3; Mostra "dopo il giro $(if ($v3) { 'giro-v3' } else { 'giro-v4' })"
  Write-Host "collegamenti: $(Collegamenti-Tutti)"
  $gr = @(Righe | Where-Object { $_.path -like '*/giro' })
  Esito "giro: nel registro «accesi insieme con lo stesso ID», RustDesk fermato" ($g -match "RustDesk e FastmediaAssistenza accesi insieme con lo stesso ID \($idVecchio\): RustDesk fermato e disattivato")
  Parcheggiato $idVecchio
  Esito "giro: FastmediaAssistenza acceso con lo stesso ID" ((Stato FastmediaAssistenza) -eq "Running/Automatic" -and (Leggi-Id $fmExe) -eq $idVecchio) (Stato FastmediaAssistenza)
  Esito "giro: alla console FastmediaAssistenza con l'ID giusto, niente ripiego, niente esito" ($gr.Count -eq 1 -and $gr[0].programma -eq 'FastmediaAssistenza' -and $gr[0].id -eq $idVecchio -and -not $gr[0].ripiego_motivo -and -not $gr[0].esito) ((Righe) | ConvertTo-Json -Compress)
  Esito "giro: RustDesk non tolto subito (si toglie dal giorno dopo), nessun segno del ripiego" ((Test-Path $rdExe) -and $g -match 'si toglie dal giorno dopo' -and -not (Test-Path $segnoRip))
  Remove-Item ricevuti.jsonl -EA SilentlyContinue
  $g = Giro; Mostra "dopo il giro dopo"
  Esito "giro dopo: niente da fare (RustDesk resta fermo, FastmediaAssistenza acceso, nessun ripiego)" ($g -notmatch 'accesi insieme' -and $g -notmatch 'ripiego' -and (Stato RustDesk) -eq "Stopped/Disabled" -and (Stato FastmediaAssistenza) -eq "Running/Automatic" -and @(Righe | Where-Object { $_.path -like '*/giro' -and $_.programma -eq 'FastmediaAssistenza' }).Count -eq 1) ((Righe) | ConvertTo-Json -Compress)
  [IO.File]::WriteAllText($segno, "$((Get-Date).ToUniversalTime().AddHours(-25).ToString('yyyy-MM-ddTHH:mm:ssZ')) $idVecchio")
  $g = Giro; Mostra "dopo il giro del giorno dopo"
  Esito "giro del giorno dopo: RustDesk tolto, FastmediaAssistenza acceso con lo stesso ID" (-not (Test-Path $rdExe) -and -not (Get-Service RustDesk -EA SilentlyContinue) -and (Stato FastmediaAssistenza) -eq "Running/Automatic" -and (Leggi-Id $fmExe) -eq $idVecchio) (Stato RustDesk)
}

if ($caso -in "giro-antivirus", "giro-senza-rustdesk", "giro-aggiornamento") {
  if ($caso -eq "giro-senza-rustdesk") {
    [IO.File]::WriteAllText($segno, "$((Get-Date).ToUniversalTime().AddHours(-25).ToString('yyyy-MM-ddTHH:mm:ssZ')) $idVecchio")
    $g = Giro
    Esito "giro del giorno dopo: RustDesk tolto" (-not (Test-Path $rdExe) -and -not (Get-Service RustDesk -EA SilentlyContinue)) (Stato RustDesk)
  }
  if ($caso -eq "giro-aggiornamento") {
    # il PC risulta con la release fm3: la console dice di aggiornare alla fm4 (stesso file vero); l'antivirus la toglie dopo
    [IO.File]::WriteAllText("$env:ProgramData\Fastmedia\programma-release.txt", "v1.5.5-fm3")
    Set-Content giro-risposta.json "{`"marchio`":{`"release`":`"v1.5.5-fm4`",`"sha256`":`"$($env:SHA_FM)`"}}"
    $av = Antivirus "aggiornamento"
  } else {
    $av = Antivirus; for ($i = 0; $i -lt 30 -and (Test-Path $fmExe); $i++) { Start-Sleep 1 }
  }
  Remove-Item ricevuti.jsonl -EA SilentlyContinue
  $g = Giro
  Start-Sleep 3; Stop-Job $av -EA SilentlyContinue; Get-Content antivirus.txt -EA SilentlyContinue | ForEach-Object { Write-Host "  antivirus: $_" }
  Mostra "dopo il giro col ripiego"
  Esito "il finto antivirus ha tolto FastmediaAssistenza.exe" ((Get-Content antivirus.txt -EA SilentlyContinue) -match '^tolto') (Get-Content antivirus.txt -EA SilentlyContinue)
  Riacceso $idVecchio "giro"
  $gr = @(Righe | Where-Object { $_.path -like '*/giro' -and $_.ripiego_motivo })
  Write-Host "console: $(Righe | ConvertTo-Json -Compress)"
  Esito "giro: alla console il ripiego col motivo (regola Kaspersky) e una password di 20 caratteri" ($gr.Count -eq 1 -and $gr[0].ripiego_motivo -match 'RustDesk ufficiale rimesso dal controllo del PC' -and $gr[0].ripiego_motivo -match 'kaspersky' -and $gr[0].ripiego_password_lunga -eq 20 -and $gr[0].id -eq $idVecchio) ($gr | ConvertTo-Json -Compress)
  if ($caso -eq "giro-senza-rustdesk") { Esito "giro: RustDesk chiesto alla console (ufficiale) e installato dal sito ufficiale" (@(Righe | Where-Object { $_.ufficiale -eq $true }).Count -eq 1 -and $g -match 'installo rustdesk-1\.5\.5-x86_64\.exe') }
  if ($caso -eq "giro-aggiornamento") { Esito "giro: aggiornamento provato e segnalato come non riuscito, poi ripiego" ($g -match 'installo FastmediaAssistenza v1\.5\.5-fm4' -and $g -match "dopo l'aggiornamento a v1\.5\.5-fm4") }
  Remove-Item ricevuti.jsonl -EA SilentlyContinue
  $g2 = Giro
  Esito "giro dopo il ripiego: RustDesk resta acceso, niente ripiego nuovo, alla console RustDesk" ((Stato RustDesk) -eq "Running/Automatic" -and -not @(Righe | Where-Object { $_.ripiego_motivo }).Count -and @(Righe | Where-Object { $_.path -like '*/giro' -and $_.programma -eq 'RustDesk' }).Count -eq 1) ((Righe) | ConvertTo-Json -Compress)
}

if ($caso -in "antivirus", "antivirus-password", "msi-antivirus") {
  if ($caso -eq "msi-antivirus") { Esito "MSI: uscita 0 (installato RustDesk ufficiale)" ($exitMsi -eq 0) $exitMsi }
  Esito "il finto antivirus ha tolto FastmediaAssistenza.exe" ((Get-Content antivirus.txt -EA SilentlyContinue) -match '^tolto') (Get-Content antivirus.txt -EA SilentlyContinue)
  Riacceso $idVecchio "ripiego"
  Esito "console: una registrazione con l'ID e una password di 20 caratteri" ($reg.Count -eq 1 -and $reg[0].id -eq $idVecchio -and $reg[0].password_lunga -eq 20) ($reg | ConvertTo-Json -Compress)
  $da = $(if ($caso -eq "msi-antivirus") { 'msi' } else { 'comando' })
  Esito "console: una installazione non riuscita da «$da» col motivo e la regola Kaspersky" ($es.Count -eq 1 -and $es[0].motivo -match 'RustDesk ufficiale' -and $es[0].motivo -match 'kaspersky' -and $es[0].da -eq $da -and $es[0].password_lunga -eq 0) ($es | ConvertTo-Json -Compress)
  Esito "resti di FastmediaAssistenza tolti (servizio, cartella, voce in App installate)" (-not (Get-Service FastmediaAssistenza -EA SilentlyContinue) -and -not (Test-Path (Split-Path $fmExe)) -and -not (Test-Path 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\FastmediaAssistenza')) "servizio $(Stato FastmediaAssistenza), cartella $(Test-Path (Split-Path $fmExe))"
}

if ($caso -eq "id-diverso") {
  Esito "ID cambiato davvero durante il comando" ((Get-Content altroid.txt -EA SilentlyContinue) -match 'ID cambiato') (Get-Content altroid.txt -EA SilentlyContinue)
  Esito "ID diverso: RustDesk rimesso com'era (Running/Automatic, stesso ID)" ((Stato RustDesk) -eq "Running/Automatic" -and (Leggi-Id $rdExe) -eq $idVecchio) (Stato RustDesk)
  Esito "ID diverso: FastmediaAssistenza tolto" (-not (Test-Path $fmExe) -and -not (Get-Service FastmediaAssistenza -EA SilentlyContinue)) (Stato FastmediaAssistenza)
  Esito "ID diverso: una riga alla console col motivo chiaro, PC non registrato" ($es.Count -eq 1 -and $es[0].motivo -match "l'ID non era piu' quello di RustDesk \($idVecchio, ora 123454321\)" -and -not $reg.Count) ((Righe) | ConvertTo-Json -Compress)
  Esito "ID diverso: segno del passaggio non scritto" (-not (Test-Path $segno))
}

if ($av) { Stop-Job $av -EA SilentlyContinue }
Get-ScheduledTask prova92 -EA SilentlyContinue | Unregister-ScheduledTask -Confirm:$false -EA SilentlyContinue
Stop-Process -Id $console.Id -Force -ErrorAction SilentlyContinue
if ($errori.Count) { Write-Host "ERRORI ($($errori.Count)): $($errori -join '; ')"; exit 1 } else { Write-Host "TUTTO OK"; exit 0 }
