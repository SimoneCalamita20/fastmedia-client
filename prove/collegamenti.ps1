# Collegamenti dei programmi di assistenza che si vedono sul desktop e nel menu Start, di tutti e dell'utente (esclusa
# l'esecuzione automatica). Decisione di Simone, 12/12/2026: deve essercene uno solo per posto, «Assistenza Fastmedia».
function Elenco-Collegamenti {
  $sh = New-Object -ComObject WScript.Shell
  @(foreach ($r in @(@("desktop", "$env:PUBLIC\Desktop"), @("desktop dell'utente", "$env:USERPROFILE\Desktop"),
                     @("menu", "$env:ProgramData\Microsoft\Windows\Start Menu"), @("menu dell'utente", "$env:APPDATA\Microsoft\Windows\Start Menu"))) {
    Get-ChildItem $r[1] -Recurse -Filter *.lnk -EA SilentlyContinue | Where-Object { $_.DirectoryName -notlike '*\StartUp' } | ForEach-Object {
      $t = $sh.CreateShortcut($_.FullName).TargetPath
      if ($t -match '\\(rustdesk|FastmediaAssistenza)\.exe$' -or $_.BaseName -match 'rustdesk|fastmedia') { "$($r[0]): $($_.BaseName) -> $($t -replace '.*\\', '')" }
    }
  }) | Sort-Object
}
function Testo-Collegamenti { (@(Elenco-Collegamenti) -join '; ').ToLower() }
function Uno-Solo($exe) { $e = ($exe -replace '.*\\', '').ToLower(); (Testo-Collegamenti) -eq "desktop: assistenza fastmedia -> $e; menu: assistenza fastmedia -> $e" }
function Collegamenti-Vecchi {
  # quelli lasciati dalle versioni di prima: si copiano da quello nuovo, aggiornando devono sparire
  foreach ($d in "$env:PUBLIC\Desktop", "$env:ProgramData\Microsoft\Windows\Start Menu\Programs") { foreach ($v in "Fastmedia Assistenza", "RustDesk Fastmedia") { Copy-Item "$d\Assistenza Fastmedia.lnk" "$d\$v.lnk" } }
}
# Collegamenti «RustDesk» che aprono un altro programma (un RustDesk del cliente installato altrove o portatile): non sono nostri e devono
# restare. Qui aprono il Blocco note. Altrui-Restano guarda e poi li toglie, per non confondere Uno-Solo.
$altrui = "$env:PUBLIC\Desktop\RustDesk.lnk", "$env:ProgramData\Microsoft\Windows\Start Menu\Programs\RustDesk\RustDesk.lnk"
function Metti-Altrui {
  $sh = New-Object -ComObject WScript.Shell
  foreach ($l in $altrui) { New-Item -ItemType Directory -Force (Split-Path $l) | Out-Null; $c = $sh.CreateShortcut($l); $c.TargetPath = "$env:windir\notepad.exe"; $c.Save() }
}
function Altrui-Restano {
  $sh = New-Object -ComObject WScript.Shell
  $si = @($altrui | Where-Object { (Test-Path $_) -and $sh.CreateShortcut($_).TargetPath -like '*\notepad.exe' }).Count -eq 2
  Remove-Item -LiteralPath $altrui -Force -EA SilentlyContinue
  Remove-Item -LiteralPath (Split-Path $altrui[1]) -Recurse -Force -EA SilentlyContinue
  $si
}
