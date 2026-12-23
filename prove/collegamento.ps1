# Lavoro 111 (Decisione 118): «Crea collegamento sul desktop» su un PC senza VBScript.
# Runner gia' isolato dalla produzione (prove/isola.ps1). Dati inventati: gli ID qui sotto non sono PC veri.
#   CASO=veloce     il codice di .github/patches/collegamento.rs compilato da solo (prove/collegamento-rs)
#   CASO=programma  il programma vero (artefatto della compilazione in programmi/nuovo, la fm4 in programmi/fm4):
#                   menu del PC nella finestra -> «Crea collegamento sul desktop», con VBScript spento e cscript bloccato
$ErrorActionPreference = "Stop"; $ProgressPreference = "SilentlyContinue"
$errori = @(); New-Item -ItemType Directory -Force foto | Out-Null
function Esito($t, $ok, $extra = "") { if ($ok) { Write-Host "PASSA    $t" } else { Write-Host "FALLISCE $t  [$extra]"; $script:errori += $t } }
$shapp = New-Object -ComObject Shell.Application
function Leggi($lnk) {
  # destinazione e argomenti letti da Windows (Shell.Application, non VBScript)
  $f = $shapp.NameSpace((Split-Path $lnk)).ParseName((Split-Path $lnk -Leaf)); $l = $f.GetLink
  @{ Path = $l.Path; Arguments = $l.Arguments }
}
function Desktop { [Environment]::GetFolderPath("Desktop") }

function Blocca-VBScript {
  # 1. Windows Script Host spento per tutto il PC; 2. cscript e wscript non partono (IFEO verso un programma che non c'e')
  New-Item -Force "HKLM:\SOFTWARE\Microsoft\Windows Script Host\Settings" | Out-Null
  Set-ItemProperty "HKLM:\SOFTWARE\Microsoft\Windows Script Host\Settings" Enabled 0 -Type DWord
  foreach ($e in "cscript.exe", "wscript.exe") {
    $k = "HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Image File Execution Options\$e"
    New-Item -Force $k | Out-Null; Set-ItemProperty $k Debugger "$env:windir\nonesiste-lavoro111.exe"
  }
  # controllo: lo stesso tipo di script che usa RustDesk 1.5.5 non deve riuscire a scrivere niente
  $vbs = "$env:TEMP\prova111.vbs"; $out = "$env:TEMP\prova111.lnk"; Remove-Item $out -EA SilentlyContinue
  [IO.File]::WriteAllText($vbs, "Set oWS = WScript.CreateObject(`"WScript.Shell`")`r`nSet oLink = oWS.CreateShortcut(`"$out`")`r`noLink.TargetPath = `"$env:windir\notepad.exe`"`r`noLink.Save`r`n")
  try { & cscript.exe //nologo $vbs 2>&1 | Out-Null } catch {}
  Start-Sleep 2
  Esito "VBScript bloccato: lo script di RustDesk non scrive il collegamento" (-not (Test-Path $out))
}

switch ($env:CASO) {
"veloce" {
  $exe = "prove\collegamento-rs\target\release\collegamento.exe"; $np = "$env:windir\System32\notepad.exe"
  Blocca-VBScript
  # 1. cartella Desktop dell'utente
  $p = (& $exe $np "123456789" | Out-String).Trim(); $att = Join-Path (Desktop) "123456789.lnk"
  Esito "collegamento creato sul desktop dell'utente" ((Test-Path $att) -and $p -eq $att) "$p / $att"
  $l = Leggi $att; Write-Host "  destinazione: $($l.Path)  argomenti: $($l.Arguments)"
  Esito "destinazione e argomenti giusti" ($l.Path -ieq $np -and $l.Arguments -eq "--connect 123456789")
  # 2. ID con i due punti: nome del file con «_», argomenti col nome vero
  & $exe $np "987654321:21118" | Out-Null; $att2 = Join-Path (Desktop) "987654321_21118.lnk"
  Esito "ID con «:» -> nome del file con «_»" ((Test-Path $att2) -and (Leggi $att2).Arguments -eq "--connect 987654321:21118")
  # 3. si apre e lancia il programma con --connect <id>
  Start-Process $att; Start-Sleep 4
  $cl = @(Get-CimInstance Win32_Process -Filter "Name='notepad.exe'" | ForEach-Object { "$($_.CommandLine)" })
  Write-Host "  processi aperti dal collegamento: $($cl -join ' | ')"
  Esito "aprendo il collegamento parte il programma con --connect 123456789" (@($cl | Where-Object { $_ -match '--connect 123456789' }).Count -ge 1)
  Get-Process notepad -EA SilentlyContinue | Stop-Process -Force
  # 4. Desktop spostato (come fa OneDrive): il collegamento va nella cartella nuova
  $usf = "HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\User Shell Folders"; $prima = (Get-Item $usf).GetValue("Desktop", $null, "DoNotExpandEnvironmentNames")
  $nuova = "$env:USERPROFILE\OneDrive - Prova\Desktop"; New-Item -ItemType Directory -Force $nuova | Out-Null
  Set-ItemProperty $usf Desktop "%USERPROFILE%\OneDrive - Prova\Desktop" -Type ExpandString
  $p = (& $exe $np "555000111" | Out-String).Trim()
  Esito "Desktop spostato da OneDrive: collegamento nella cartella nuova" ((Test-Path "$nuova\555000111.lnk") -and $p -eq "$nuova\555000111.lnk") $p
  Set-ItemProperty $usf Desktop $prima -Type ExpandString
  # 5. cartella dove non si puo' scrivere: errore, non «riuscito»
  $chiusa = "$env:TEMP\chiusa111"; New-Item -ItemType Directory -Force $chiusa | Out-Null
  & icacls $chiusa /inheritance:r /deny "*S-1-1-0:(OI)(CI)(W)" | Out-Null
  $ErrorActionPreference = "Continue"; $o = (& $exe $np "123456789" $chiusa 2>&1 | Out-String).Trim(); $c = $LASTEXITCODE; $ErrorActionPreference = "Stop"
  Write-Host "  errore scritto dal programma: $o"
  Esito "cartella chiusa: il programma dice errore" ($c -ne 0 -and -not (Test-Path "$chiusa\123456789.lnk")) "uscita $c $o"
  & icacls $chiusa /reset | Out-Null
}
"programma" {
  Add-Type -AssemblyName System.Drawing, System.Windows.Forms, UIAutomationClient, UIAutomationTypes
  Add-Type @"
using System; using System.Runtime.InteropServices; using System.Text;
public static class W {
  [DllImport("user32.dll")] public static extern bool SetForegroundWindow(IntPtr h);
  [DllImport("user32.dll")] public static extern bool MoveWindow(IntPtr h, int x, int y, int w, int a, bool r);
  [DllImport("user32.dll")] public static extern bool SetCursorPos(int x, int y);
  [DllImport("user32.dll")] public static extern void mouse_event(uint f, uint x, uint y, uint d, UIntPtr e);
  [DllImport("user32.dll")] public static extern bool SetProcessDPIAware();
  [DllImport("user32.dll", CharSet = CharSet.Unicode)] public static extern IntPtr FindWindow(string c, string t);
  [DllImport("user32.dll", CharSet = CharSet.Unicode)] public static extern int GetWindowText(IntPtr h, StringBuilder s, int n);
  public delegate bool EnumProc(IntPtr h, IntPtr l);
  [DllImport("user32.dll")] public static extern bool EnumChildWindows(IntPtr h, EnumProc p, IntPtr l);
  [DllImport("user32.dll")] public static extern bool PostMessage(IntPtr h, uint m, IntPtr w, IntPtr l);
  public static string Testo(IntPtr box) {
    var sb = new StringBuilder();
    EnumChildWindows(box, (c, l) => { var t = new StringBuilder(1024); GetWindowText(c, t, 1024); if (t.Length > 0) sb.Append(t.ToString()).Append(" | "); return true; }, IntPtr.Zero);
    return sb.ToString();
  }
}
"@
  [W]::SetProcessDPIAware() | Out-Null
  $app = "FastmediaAssistenza"; $prog = "$env:ProgramFiles\$app\$app.exe"
  function Foto($nome) {
    $b = [Windows.Forms.Screen]::PrimaryScreen.Bounds
    $i = New-Object Drawing.Bitmap $b.Width, $b.Height; $g = [Drawing.Graphics]::FromImage($i)
    $g.CopyFromScreen($b.Location, [Drawing.Point]::Empty, $b.Size); $i.Save("$PWD\foto\$nome.png", [Drawing.Imaging.ImageFormat]::Png); $g.Dispose(); $i.Dispose()
  }
  function Clic($x, $y) { [W]::SetCursorPos($x, $y) | Out-Null; Start-Sleep -m 300; [W]::mouse_event(2, 0, 0, 0, [UIntPtr]::Zero); Start-Sleep -m 80; [W]::mouse_event(4, 0, 0, 0, [UIntPtr]::Zero); Start-Sleep 1 }
  function Finestra { @(Get-Process $app -EA SilentlyContinue | Where-Object { $_.MainWindowHandle -ne 0 -and $_.MainWindowTitle -notmatch '^\s*$' })[0] }
  function Chiudi { Get-CimInstance Win32_Process -Filter "Name='$app.exe'" | Where-Object { "$($_.CommandLine)" -notmatch '--(service|server)' } | ForEach-Object { Stop-Process -Id $_.ProcessId -Force -EA SilentlyContinue }; Start-Sleep 2 }
  function Trova($nome) {
    # elemento della finestra col nome dato (Flutter lo espone a UI Automation), $null se non c'e'
    $c = New-Object Windows.Automation.PropertyCondition([Windows.Automation.AutomationElement]::NameProperty, $nome)
    [Windows.Automation.AutomationElement]::RootElement.FindFirst([Windows.Automation.TreeScope]::Descendants, $c)
  }
  function ClicSu($el) { $r = $el.Current.BoundingRectangle; Clic ([int]($r.X + $r.Width / 2)) ([int]($r.Y + $r.Height / 2)) }
  function Nomi($quanti = 60) {
    $tutti = [Windows.Automation.AutomationElement]::RootElement.FindAll([Windows.Automation.TreeScope]::Descendants, [Windows.Automation.Condition]::TrueCondition)
    @($tutti | Where-Object { $_.Current.Name } | Select-Object -First $quanti | ForEach-Object { try { "'$($_.Current.Name)' @$($_.Current.BoundingRectangle.X),$($_.Current.BoundingRectangle.Y)" } catch { "'$($_.Current.Name)'" } })
  }
  function Profilo {
    # programma in italiano, sulla scheda «Recenti», con un PC finto tra i recenti
    $d = "$env:APPDATA\$app\config"; New-Item -ItemType Directory -Force "$d\peers" | Out-Null
    [IO.File]::WriteAllText("$d\$($app)_local.toml", "[options]`nlang = 'it'`n`n[ui_flutter]`npeer-tab-index = '0'`npeer-card-ui-type = '1'`n")
    [IO.File]::WriteAllText("$d\peers\123456789.toml", "password = []`n`n[info]`nusername = 'prova'`nhostname = 'PC-PROVA-111'`nplatform = 'Windows'`n")
  }
  function Installa($da) {
    $f = "$env:TEMP\$app.exe"; Copy-Item $da $f -Force
    $p = Start-Process $f "--silent-install" -PassThru
    for ($i = 0; $i -lt 90; $i++) { Start-Sleep 2; if ($p.HasExited -and (Test-Path $prog) -and "$((Get-Service $app -EA SilentlyContinue).Status)" -eq "Running") { break } }
    Start-Sleep 5; Esito "$da installato" ((Test-Path $prog) -and "$((Get-Service $app -EA SilentlyContinue).Status)" -eq "Running")
  }
  function Disinstalla {
    Chiudi; $p = Start-Process $prog "--uninstall" -PassThru; $p.WaitForExit(180000) | Out-Null
    for ($i = 0; $i -lt 60 -and (Test-Path $prog); $i++) { Start-Sleep 2 }; Start-Sleep 5
  }
  function Prova($quale, $atteso) {
    $lnk = Join-Path (Desktop) "123456789.lnk"; Remove-Item $lnk -EA SilentlyContinue
    Chiudi; Profilo; Start-Process $prog -WorkingDirectory "C:\"
    for ($i = 0; $i -lt 40 -and -not (Finestra); $i++) { Start-Sleep 1 }
    $f = Finestra; Esito "$quale`: la finestra si apre" ([bool]$f); if (-not $f) { Foto "$quale-0"; return }
    Start-Sleep 5; [W]::MoveWindow($f.MainWindowHandle, 10, 10, 980, 680, $true) | Out-Null; [W]::SetForegroundWindow($f.MainWindowHandle) | Out-Null; Start-Sleep 12
    Foto "$quale-1-recenti"
    # menu del PC: il pulsante «...» della scheda del PC (UI Automation; se Flutter non lo espone, la posizione misurata nella foto)
    # posizione misurata nella foto del giro 51383698489 (finestra 980x680 in 10,10): i tre puntini della scheda del PC
    Clic 436 327
    Start-Sleep 3; Foto "$quale-2-menu"
    $voce = Trova "Crea collegamento sul desktop"
    # voce del menu misurata nella foto del giro 51384205853 (UI Automation non la trova per nome)
    if ($voce) { ClicSu $voce } elseif ($true) { Clic 559 574 } else { Write-Host "voce non trovata da UI Automation; elementi visti col menu aperto: $((Nomi 120) -join '; ')"; Foto "$quale-2b-menu" }
    Start-Sleep 6; Foto "$quale-3-dopo"
    $box = [W]::FindWindow("#32770", $app); $testo = if ($box -ne [IntPtr]::Zero) { [W]::Testo($box) } else { "" }
    Write-Host "$quale`: finestra del programma dopo il clic: '$testo'"
    $c = Test-Path $lnk
    if ($atteso -is [string]) {   # «errore» (attenzione: $true -eq "errore" in PowerShell e' vero)
      Esito "$quale`: il programma dice che NON e' riuscito, col motivo" ($testo -match 'Non . stato possibile creare il collegamento' -and $testo -match 'Motivo')
      Esito "$quale`: nessun collegamento nella cartella chiusa" (-not (Test-Path "$env:TEMP\chiusa111\123456789.lnk"))
    } elseif ($atteso) {
      Esito "$quale`: collegamento creato sul desktop con VBScript bloccato" $c
      Esito "$quale`: il programma dice che e' riuscito" ($testo -match 'Collegamento creato sul desktop')
      if ($c) {
        $l = Leggi $lnk; Write-Host "  destinazione: $($l.Path)  argomenti: $($l.Arguments)"
        Esito "$quale`: destinazione $app.exe e argomenti --connect 123456789" ($l.Path -ieq $prog -and $l.Arguments -eq "--connect 123456789")
        if ($box -ne [IntPtr]::Zero) { [W]::PostMessage($box, 0x0010, [IntPtr]::Zero, [IntPtr]::Zero) | Out-Null }
        Chiudi; Start-Process $lnk; Start-Sleep 10
        $cl = @(Get-CimInstance Win32_Process -Filter "Name='$app.exe'" | ForEach-Object { "$($_.CommandLine)" })
        Write-Host "  processi: $(($cl | ForEach-Object { $_ -replace '.*\.exe"?\s*', '' }) -join ' | ')"
        Esito "$quale`: aprendo il collegamento parte $app --connect 123456789" (@($cl | Where-Object { $_ -match '--connect 123456789' }).Count -ge 1)
        Foto "$quale-4-collegamento-aperto"
      }
    } else {
      Esito "$quale (controllo): con VBScript bloccato il collegamento NON si crea" (-not $c)
    }
    if ($box -ne [IntPtr]::Zero) { [W]::PostMessage($box, 0x0010, [IntPtr]::Zero, [IntPtr]::Zero) | Out-Null }
    Chiudi
  }
  Blocca-VBScript
  # prima la fm4 (controllo: deve NON riuscire, se no il blocco non blocca e la prova non dimostra niente), poi la build nuova
  if (Test-Path programmi\fm4\FastmediaAssistenza.exe) { Installa programmi\fm4\FastmediaAssistenza.exe; Prova "fm4" $false; Disinstalla }
  Installa programmi\nuovo\FastmediaAssistenza.exe; Prova "nuovo" $true
  # Desktop dove non si puo' scrivere: il programma deve dire che non e' riuscito (prima diceva sempre «Riuscito»)
  $usf = "HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\User Shell Folders"; $prima = (Get-Item $usf).GetValue("Desktop", $null, "DoNotExpandEnvironmentNames")
  $chiusa = "$env:TEMP\chiusa111"; New-Item -ItemType Directory -Force $chiusa | Out-Null
  & icacls $chiusa /inheritance:r /deny "*S-1-1-0:(OI)(CI)(W)" | Out-Null
  Set-ItemProperty $usf Desktop $chiusa -Type ExpandString
  Prova "nuovo-errore" "errore"
  Set-ItemProperty $usf Desktop $prima -Type ExpandString; & icacls $chiusa /reset | Out-Null
  # il file .url della console (master/app/scheda_pc.py, testo_collegamento: stesso formato, PC e chiave finti) apre il programma
  $chiave = [uri]::EscapeDataString("Ab+cd=").Replace("%2F", "/")
  $url = "[InternetShortcut]`r`nURL=fastmediaassistenza://connect/123456789@sede-a.prova.invalid?key=$chiave`r`nIconFile=$prog`r`nIconIndex=0`r`n"
  Add-Type -AssemblyName Microsoft.VisualBasic
  function Aperto { @(Get-CimInstance Win32_Process -Filter "Name='$app.exe'" | Where-Object { "$($_.CommandLine)" -match 'fastmediaassistenza://connect/123456789@sede-a\.prova\.invalid' }).Count -ge 1 }
  function Avviso { @(Get-Process | Where-Object { $_.MainWindowTitle -match 'Security Warning|Avviso di sicurezza' })[0] }
  function ApriUrl($f) { Chiudi; Start-Process explorer.exe "`"$f`""; Start-Sleep 10 }
  # 1. file salvato (senza il segno «da internet»)
  $f = Join-Path (Desktop) "PC-PROVA-111.url"; [IO.File]::WriteAllText($f, $url, [Text.Encoding]::ASCII)
  ApriUrl $f; Foto "url-1-salvato"
  Esito "file .url della console: apre $app collegato al PC" (Aperto)
  # 2. lo stesso file scaricato da un browser (segno «da internet»): Windows chiede, poi «Apri»
  $f = Join-Path (Desktop) "PC-PROVA-112.url"; [IO.File]::WriteAllText($f, $url, [Text.Encoding]::ASCII)
  Set-Content -LiteralPath $f -Stream Zone.Identifier -Value "[ZoneTransfer]`r`nZoneId=3`r`nHostUrl=http://console.prova.invalid/"
  ApriUrl $f; Foto "url-2-scaricato"; $a = Avviso
  Write-Host "file .url scaricato: avviso di Windows = '$(if ($a) { $a.MainWindowTitle })'; programma aperto senza conferma = $(Aperto)"
  Esito "file .url scaricato: Windows chiede prima di aprirlo" ([bool]$a -and -not (Aperto))
  if ($a) { [Microsoft.VisualBasic.Interaction]::AppActivate($a.Id); Start-Sleep 1; [Windows.Forms.SendKeys]::SendWait("%o"); Start-Sleep 10 }
  Foto "url-3-dopo-apri"
  Esito "file .url scaricato: dopo «Apri» si apre $app collegato al PC" (Aperto)
  # 3. di nuovo, senza «Sblocca»: chiede ancora? Poi «Sblocca» (Unblock-File = Proprieta' -> Sblocca) e niente piu' domanda
  ApriUrl $f; $a = Avviso; Write-Host "file .url scaricato, secondo doppio clic: avviso di nuovo = $([bool]$a)"
  if ($a) { Stop-Process -Id $a.Id -Force -EA SilentlyContinue }
  Unblock-File -LiteralPath $f; ApriUrl $f; Foto "url-4-sbloccato"
  Esito "file .url sbloccato: si apre senza domande" ((-not (Avviso)) -and (Aperto))
  Get-Process | Where-Object { $_.MainWindowTitle -match 'Security Warning|Avviso di sicurezza' } | Stop-Process -Force -EA SilentlyContinue
  Chiudi
}
default { throw "caso sconosciuto" }
}
if ($errori.Count) { Write-Host "ERRORI: $($errori -join '; ')"; exit 1 } else { Write-Host "TUTTO OK" }
