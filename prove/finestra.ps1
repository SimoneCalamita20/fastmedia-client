# Prove che GUARDANO la finestra del programma (runner gia' isolato dalla produzione: prove/isola.ps1).
# Installa, apre il programma da utente e salva le foto in foto/ (artefatto del giro). Le foto si guardano a mano: qui si
# controlla solo quello che si puo' leggere (chiamate ricevute, accesso vecchio cancellato, schema dei collegamenti).
# Dati inventati. ID e password che si vedono sono del runner, che sparisce a fine giro e non e' registrato da nessuna parte.
$ErrorActionPreference = "Stop"; $ProgressPreference = "SilentlyContinue"
. ./prove/collegamenti.ps1
$errori = @(); New-Item -ItemType Directory -Force foto | Out-Null
function Esito($t, $ok, $extra = "") { if ($ok) { Write-Host "PASSA    $t" } else { Write-Host "FALLISCE $t  [$extra]"; $script:errori += $t } }
Add-Type -AssemblyName System.Drawing, System.Windows.Forms
Add-Type @"
using System; using System.Runtime.InteropServices;
public static class W {
  [StructLayout(LayoutKind.Sequential)] public struct R { public int L, T, Ri, B; }
  [DllImport("user32.dll")] public static extern bool GetWindowRect(IntPtr h, out R r);
  [DllImport("user32.dll")] public static extern bool SetForegroundWindow(IntPtr h);
  [DllImport("user32.dll")] public static extern bool MoveWindow(IntPtr h, int x, int y, int w, int a, bool r);
  [DllImport("user32.dll")] public static extern bool SetCursorPos(int x, int y);
  [DllImport("user32.dll")] public static extern void mouse_event(uint f, uint x, uint y, uint d, UIntPtr e);
  [DllImport("user32.dll")] public static extern bool SetProcessDPIAware();
  [DllImport("user32.dll", CharSet = CharSet.Unicode)] public static extern IntPtr FindWindow(string c, string t);
}
"@
[W]::SetProcessDPIAware() | Out-Null
$n = @{}; python prove/nomi-msi.py | ForEach-Object { $k, $v = $_ -split '=', 2; $n[$k] = $v }
$prog = @{ RustDesk = "$env:ProgramFiles\RustDesk\rustdesk.exe"; FastmediaAssistenza = "$env:ProgramFiles\FastmediaAssistenza\FastmediaAssistenza.exe" }

function Modo($m) { [IO.File]::WriteAllText("$PWD\api-modo.txt", $m) }
function Chiamate { @(Get-Content api-chiamate.txt -EA SilentlyContinue) }
function Finestra($app) { @(Get-Process $app -EA SilentlyContinue | Where-Object { $_.MainWindowHandle -ne 0 })[0] }
function Posto($app, $titolo = $app) {
  # la finestra sempre nello stesso punto, cosi' i clic cadono dove devono (il programma a volte la rimette a posto da solo)
  $h = [W]::FindWindow([NullString]::Value, $titolo); if ($h -eq [IntPtr]::Zero) { $f = Finestra $app; if ($f) { $h = $f.MainWindowHandle } }
  if ($h -ne [IntPtr]::Zero) { [W]::MoveWindow($h, 10, 10, 980, 680, $true) | Out-Null; [W]::SetForegroundWindow($h) | Out-Null; Start-Sleep 2 }
}
function Foto($nome) {
  $b = [Windows.Forms.Screen]::PrimaryScreen.Bounds
  $i = New-Object Drawing.Bitmap $b.Width, $b.Height; $g = [Drawing.Graphics]::FromImage($i)
  $g.CopyFromScreen($b.Location, [Drawing.Point]::Empty, $b.Size); $i.Save("$PWD\foto\$nome.png", [Drawing.Imaging.ImageFormat]::Png)
  $g.Dispose(); $i.Dispose(); Write-Host "foto: $nome ($($b.Width)x$($b.Height))"
}
function FotoDesktop($nome) {
  # il desktop e il menu Start come li vede chi usa il PC: finestre ridotte a icona, poi la ricerca del nome
  (New-Object -ComObject Shell.Application).MinimizeAll(); Start-Sleep 10; Foto "$nome-desktop"
  [Windows.Forms.SendKeys]::SendWait("^{ESC}"); Start-Sleep 3; [Windows.Forms.SendKeys]::SendWait("assistenza"); Start-Sleep 6; Foto "$nome-menu-start"
  [Windows.Forms.SendKeys]::SendWait("{ESC}"); Start-Sleep 1; [Windows.Forms.SendKeys]::SendWait("{ESC}"); Start-Sleep 1
  Write-Host "collegamenti: $(Testo-Collegamenti)"
}
function Chiudi($app) {
  # solo le finestre dell'utente: il servizio e il suo --server restano accesi
  Get-CimInstance Win32_Process -Filter "Name='$app.exe'" | Where-Object { "$($_.CommandLine)" -notmatch '--(service|server)' } | ForEach-Object { Stop-Process -Id $_.ProcessId -Force -EA SilentlyContinue }
  Start-Sleep 2
}
function Apri($app, $nome, $attesa = 20, $cred = $null) {
  $x = @{ FilePath = $prog[$app]; WorkingDirectory = "C:\" }; if ($cred) { $x.Credential = $cred; $x.LoadUserProfile = $true }
  Start-Process @x
  for ($i = 0; $i -lt 30 -and -not (Finestra $app); $i++) { Start-Sleep 1 }
  $f = Finestra $app; Esito "$nome`: la finestra si apre" ([bool]$f); if (-not $f) { Foto $nome; return }
  Start-Sleep 3; Posto $app; Start-Sleep $attesa; Posto $app; Write-Host "titolo della finestra: $((Finestra $app).MainWindowTitle)"; Foto $nome
}
function Clic($x, $y) { [W]::SetCursorPos($x, $y) | Out-Null; Start-Sleep -m 300; [W]::mouse_event(2, 0, 0, 0, [UIntPtr]::Zero); Start-Sleep -m 80; [W]::mouse_event(4, 0, 0, 0, [UIntPtr]::Zero); Start-Sleep 1 }
function DoppioClic($x, $y) {
  # due clic ravvicinati (meno di 300 millisecondi), senza le pause di Clic
  [W]::SetCursorPos($x, $y) | Out-Null; Start-Sleep -m 500
  foreach ($k in 1, 2) { [W]::mouse_event(2, 0, 0, 0, [UIntPtr]::Zero); Start-Sleep -m 30; [W]::mouse_event(4, 0, 0, 0, [UIntPtr]::Zero); Start-Sleep -m 90 }
}
function Scrivi($t) { [Windows.Forms.SendKeys]::SendWait($t); Start-Sleep 1 }
function Locale($app, $vecchio, $radice = $env:APPDATA) {
  # profilo dell'utente: programma in italiano, aperto sulla rubrica; con «vecchio» anche un accesso di prima (finto)
  $d = "$radice\$app\config"; New-Item -ItemType Directory -Force $d | Out-Null; $o = "lang = 'it'`n"
  if ($vecchio) { $o += "access_token = 'accessofintodiprima'`nuser_info = '{`"name`":`"tecnico.prova`",`"display_name`":`"`",`"email`":`"`",`"note`":`"`",`"status`":1,`"is_admin`":false}'`n" }
  [IO.File]::WriteAllText("$d\$($app)_local.toml", "[options]`n$o`n[ui_flutter]`npeer-tab-index = '3'`n")
}
function HaAccesso($app) { $t = Get-Content -Raw "$env:APPDATA\$app\config\$($app)_local.toml"; [bool]([regex]::Match($t, "(?m)^access_token\s*=\s*['""][^'""]+").Success) }
function Config($api) { $j = '{"host":"sede-a.prova.invalid","api":"' + $api + '","key":"' + $n.chiaveA + '"}'; $b = [Convert]::ToBase64String([Text.Encoding]::ASCII.GetBytes($j)).Replace('+', '-').Replace('/', '_').ToCharArray(); [array]::Reverse($b); -join $b }
function InstallaExe($da, $app) {
  # il file col nome che da' la console, installato come premendo «Installa»
  $f = "$env:TEMP\$($app.ToLower().Replace('fastmediaassistenza','FastmediaAssistenza'))-licensed-$(Config 'http://127.0.0.1:8800').exe"; Copy-Item $da $f -Force
  $p = Start-Process $f "--silent-install" -PassThru
  for ($i = 0; $i -lt 90; $i++) { Start-Sleep 2; if ($p.HasExited -and (Test-Path $prog[$app]) -and "$((Get-Service $app -EA SilentlyContinue).Status)" -eq "Running") { break } }
  Start-Sleep 5; $f
}
function Servizio2($app) { "$(Get-Content -Raw "$env:windir\ServiceProfiles\LocalService\AppData\Roaming\$app\config\$($app)2.toml" -EA SilentlyContinue)" }
function Impostazioni($app, $quando) { Write-Host "impostazioni del servizio $quando`:"; (Servizio2 $app) -split "`n" | Where-Object { $_ -match '^(custom-rendezvous-server|api-server|key)' } | ForEach-Object { Write-Host "  $_" } }
function Diagnosi($app, $quando) {
  # solo si'/no e righe del registro sull'importazione: mai i valori
  $t = "$(Get-Content -Raw "$env:APPDATA\$app\config\$app.toml" -EA SilentlyContinue)"; $t2 = "$(Get-Content -Raw "$env:APPDATA\$app\config\$($app)2.toml" -EA SilentlyContinue)"
  Write-Host "diagnosi $quando`: file dell'utente=$([bool]$t) id=$($t -match "(?m)^enc_id\s*=\s*'[^']+") coppia di chiavi=$($t -match '(?s)key_pair\s*=\s*\[\s*\[\s*\d') server nel file dell'utente=$($t2 -match 'sede-a\.prova\.invalid')"
  Get-ChildItem "$env:APPDATA\$app\log", "$env:windir\ServiceProfiles\LocalService\AppData\Roaming\$app\log", "$env:windir\System32\config\systemprofile\AppData\Roaming\$app\log" -Recurse -File -EA SilentlyContinue |
    Select-String -Pattern 'import config|Empty source config|config2? written|Generated new keypair' | ForEach-Object { Write-Host "diagnosi registro $($_.Path.Replace($env:APPDATA,'utente').Replace($env:windir,'windows')): $(($_.Line -replace 'for id:.*','') )" }
}
function Id($e) { for ($i = 0; $i -lt 20; $i++) { $x = ((& $e --get-id | Out-String).Trim()) -replace '[^0-9]', ''; if ($x) { return $x }; Start-Sleep 2 }; "" }

Modo "vecchia"; Remove-Item api-chiamate.txt -EA SilentlyContinue
$api = Start-Process python -ArgumentList "prove/api-finta.py" -PassThru -NoNewWindow; Start-Sleep 3

switch -Regex ($env:CASO) {
"^(cliente-marchio|cliente-rustdesk)$" {
  $app = if ($env:CASO -eq "cliente-marchio") { "FastmediaAssistenza" } else { "RustDesk" }
  $quale = if ($app -eq "RustDesk") { "Fastmedia-Assistenza.msi" } else { "Fastmedia-Assistenza-marchio.msi" }
  $f = "$env:USERPROFILE\Downloads\Fastmedia-Assistenza-Prova-licensed-$($n.finestra).msi"; New-Item -ItemType Directory -Force (Split-Path $f) | Out-Null; Copy-Item "msi/$quale" $f
  $p = Start-Process msiexec.exe -ArgumentList "/i `"$f`" /qn" -PassThru; $p.WaitForExit(900000) | Out-Null
  Esito "MSI installato" ($p.ExitCode -eq 0) $p.ExitCode
  Chiudi $app
  Esito "un solo collegamento «Assistenza Fastmedia» sul desktop e uno nel menu Start" (Uno-Solo $prog[$app]) (Testo-Collegamenti)
  FotoDesktop "$($env:CASO)-0"
  Locale $app $false; Apri $app "$($env:CASO)-1-pulito"
  # Informazioni: la nota «Basato su RustDesk» e l'indirizzo dei sorgenti (AGPL-3.0)
  Clic 887 24; Start-Sleep 4; Foto "$($env:CASO)-1b-impostazioni"; Clic 118 383; Start-Sleep 4; Foto "$($env:CASO)-1c-informazioni"
  Chiudi $app; Locale $app $true; Modo "vecchia"; Apri $app "$($env:CASO)-2-accesso-vecchio-sede-di-oggi"
  Esito "la sede di oggi (410) lascia l'accesso vecchio nel profilo" (HaAccesso $app)
  Chiudi $app; Locale $app $true; Modo "nuova"; Remove-Item api-chiamate.txt; Apri $app "$($env:CASO)-3-accesso-vecchio-sede-corretta"
  Chiamate | Select-Object -Unique | ForEach-Object { Write-Host "  | $_" }
  Esito "chiesto currentUser, risposto 401" (@(Chiamate | Where-Object { $_ -eq 'POST /api/currentUser -> 401' }).Count -ge 1)
  Esito "la sede corretta (401) fa cancellare l'accesso vecchio" (-not (HaAccesso $app))
  # utente che non e' amministratore del PC
  Chiudi $app
  $pw = "Pv1!" + [guid]::NewGuid().ToString("N").Substring(0, 16); New-LocalUser normale -Password (ConvertTo-SecureString $pw -AsPlainText -Force) | Out-Null
  Add-LocalGroupMember -SID S-1-5-32-545 -Member normale -EA SilentlyContinue
  $c = New-Object Management.Automation.PSCredential("$env:COMPUTERNAME\normale", (ConvertTo-SecureString $pw -AsPlainText -Force))
  try { Apri $app "$($env:CASO)-4-utente-normale" 20 $c } catch { Write-Host "utente normale: non si riesce ad aprire ($($_.Exception.Message))" }
}
"^tecnici$" {
  $app = "FastmediaAssistenza"; Modo "console"
  if (Test-Path msi/Fastmedia-Tecnici-marchio.msi) {
    $f = "$env:TEMP\Fastmedia-Tecnici-marchio-licensed-$($n.finestra).msi"; Copy-Item msi/Fastmedia-Tecnici-marchio.msi $f
    $p = Start-Process msiexec.exe -ArgumentList "/i `"$f`" /qn" -PassThru; $p.WaitForExit(900000) | Out-Null; Esito "MSI dei tecnici col marchio installato" ($p.ExitCode -eq 0) $p.ExitCode
  } else {
    InstallaExe "msi/programmi/FastmediaAssistenza.exe" $app | Out-Null
    # come fa l'MSI (e il comando «Altri modi» della pagina): --config da amministratore
    & $prog[$app] --config (Config 'http://127.0.0.1:8800') | Out-Null; Start-Sleep 4
  }
  Impostazioni $app "dopo l'installazione"
  Esito "il servizio usa la console come server API" ((Servizio2 $app) -match "api-server = 'http://127.0.0.1:8800'")
  Esito "un solo collegamento «Assistenza Fastmedia» sul desktop e uno nel menu Start" (Uno-Solo $prog[$app]) (Testo-Collegamenti)
  FotoDesktop "tecnici-0"
  $k = "Registry::HKEY_CLASSES_ROOT\fastmediaassistenza\shell\open\command"
  Esito "schema fastmediaassistenza:// registrato" ((Test-Path $k) -and (Get-Item $k).GetValue("") -match 'FastmediaAssistenza\.exe')
  Esito "rustdesk:// NON registrato dal programma col marchio" (-not (Test-Path "Registry::HKEY_CLASSES_ROOT\rustdesk"))
  Chiudi $app; Locale $app $false; Apri $app "tecnici-1-da-accedere"
  # utente e password (finti: qui la console e' prove/api-finta.py, quindi niente codice dei due passaggi)
  Clic 606 466; Start-Sleep 4; Foto "tecnici-2-finestra-di-accesso"
  Clic 520 291; Scrivi "tecnico.prova"; Clic 500 344; Scrivi "passwordfinta"; Clic 500 402; Start-Sleep 8; Foto "tecnici-3-entrato-con-password"
  Esito "entrato con utente e password" ((HaAccesso $app) -and @(Chiamate | Where-Object { $_ -eq 'POST /api/login -> 200' }).Count -eq 1)
  # senza toccare niente deve aprirsi la rubrica dei clienti (predefinita nel programma, non scritta nel profilo)
  Esito "dopo «Accedi» si apre da sola la rubrica «Clienti Fastmedia»" (@(Chiamate | Where-Object { $_ -match '/api/ab/peers.*fastmedia-clienti.* -> 200' }).Count -ge 1)
  # «Collegati» dalla rubrica: doppio clic sul primo PC, prima di aprire la tendina (se resta aperta il primo clic serve solo a chiuderla)
  Posto $app; Foto "tecnici-4-rubrica-clienti"; DoppioClic 555 350; Start-Sleep 10; Foto "tecnici-6-collegati-dalla-rubrica"
  Chiudi $app; Apri $app "tecnici-6b-riaperto"; Clic 420 330; Start-Sleep 3; Foto "tecnici-5-la-tendina-resta-libera"; Scrivi "{ESC}"
  # Microsoft: il programma apre il browser e aspetta; la pagina finta dice subito di si'
  Chiudi $app; Locale $app $false; Remove-Item oidc.txt -EA SilentlyContinue; Apri $app "tecnici-7-prima-di-microsoft"
  Clic 606 466; Start-Sleep 4; Clic 500 475; Start-Sleep 15
  Get-Process msedge, chrome, firefox -EA SilentlyContinue | Stop-Process -Force -EA SilentlyContinue; Start-Sleep 4
  Posto $app; Foto "tecnici-8-entrato-con-microsoft"
  Esito "entrato con Microsoft (pagina e console finte)" ((HaAccesso $app) -and @(Chiamate | Where-Object { $_ -match 'auth-query.* -> 200' }).Count -ge 1)
  Get-Process msedge, chrome, firefox -EA SilentlyContinue | Stop-Process -Force -EA SilentlyContinue
  # «Collegati» della console, col programma chiuso e poi aperto
  foreach ($g in "chiuso", "aperto") {
    if ($g -eq "chiuso") { Chiudi $app }
    Start-Process "fastmediaassistenza://connect/320000001@sede-a.prova.invalid?key=$([uri]::EscapeDataString($n.chiaveA))&password=passwordfinta"
    Start-Sleep 14; Foto "tecnici-9-collegati-dalla-console-programma-$g"
  }
  Chiamate | ForEach-Object { $_ -replace 'auth-query\S*', 'auth-query' } | Select-Object -Unique | ForEach-Object { Write-Host "  | $_" }
  # chi ha gia' il RustDesk ufficiale: i due programmi insieme
  $id = Id $prog[$app]; InstallaExe "msi/programmi/$((Get-Content -Raw msi/pacchetti.json | ConvertFrom-Json).rustdesk.file)" "RustDesk" | Out-Null; $id2 = Id $prog.RustDesk
  Write-Host "due programmi insieme: stesso ID = $($id -eq $id2); servizi: $((Get-Service RustDesk, FastmediaAssistenza -EA SilentlyContinue | ForEach-Object { "$($_.Name) $($_.Status)" }) -join ', ')"
  Esito "installato anche RustDesk: i due schemi ci sono tutti e due" ((Test-Path $k) -and (Test-Path "Registry::HKEY_CLASSES_ROOT\rustdesk\shell\open\command"))
}
"^tecnici-installa$" {
  # la strada di chi scarica il file .exe dalla pagina: lo apre e preme «Installa»
  $app = "FastmediaAssistenza"; Modo "console"; Locale $app $false
  $f = "$env:TEMP\FastmediaAssistenza-licensed-$(Config 'http://127.0.0.1:8800').exe"; Copy-Item msi/programmi/FastmediaAssistenza.exe $f -Force
  $prog.porta = $f
  Start-Process $f; for ($i = 0; $i -lt 40 -and -not (Finestra $app); $i++) { Start-Sleep 1 }
  Start-Sleep 12; Posto $app; Foto "installa-1-file-aperto"
  Get-Process | Where-Object { $_.MainWindowHandle -ne 0 } | ForEach-Object { Write-Host "  finestra: $($_.Name) $($_.MainWindowTitle)" }
  Clic 118 640; Start-Sleep 8; Posto $app "$app - Install"; Foto "installa-2-pagina-installa"
  Diagnosi $app "prima di installare"
  # «Accetta e installa» sta sempre li' (misurato nella foto del giro 48987550836: 478,437 dall'angolo della finestra)
  $h = [W]::FindWindow([NullString]::Value, "$app - Install"); $q = New-Object W+R; [W]::GetWindowRect($h, [ref]$q) | Out-Null
  if ($q.Ri - $q.L -ge 900) { Clic ($q.Ri - 8 - 324) ($q.T + 427) } else { Clic 580 491 }
  for ($i = 0; $i -lt 60 -and "$((Get-Service $app -EA SilentlyContinue).Status)" -ne "Running"; $i++) { Start-Sleep 2 }
  Start-Sleep 25; Posto $app; Foto "installa-3-installato"
  Esito "premuto «Accetta e installa»: programma installato e servizio acceso" ((Test-Path $prog[$app]) -and "$((Get-Service $app -EA SilentlyContinue).Status)" -eq "Running")
  Esito "un solo collegamento «Assistenza Fastmedia» sul desktop e uno nel menu Start" (Uno-Solo $prog[$app]) (Testo-Collegamenti)
  Impostazioni $app "dopo «Accetta e installa»"
  Diagnosi $app "dopo"
  FotoDesktop "installa-4"
  Esito "le impostazioni del nome del file restano dopo l'installazione" ((Servizio2 $app) -match "api-server = 'http://127.0.0.1:8800'" -and (Servizio2 $app) -match "sede-a.prova.invalid")
  Get-Process | Where-Object { $_.MainWindowHandle -ne 0 } | ForEach-Object { Write-Host "  finestra: $($_.Name) $($_.MainWindowTitle)" }
  Chiamate | Select-Object -Unique | ForEach-Object { Write-Host "  | $_" }
}
default { throw "caso sconosciuto" }
}
Stop-Process -Id $api.Id -Force -EA SilentlyContinue
if ($errori.Count) { Write-Host "ERRORI: $($errori -join '; ')"; exit 1 } else { Write-Host "TUTTO OK (le foto vanno guardate)" }
