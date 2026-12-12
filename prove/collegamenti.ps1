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
