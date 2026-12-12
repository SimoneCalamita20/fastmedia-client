# Prova minima: cosa vale OriginalDatabase (nome del file .msi) nei vari casi. Serve al lavoro «MSI unico».
$ErrorActionPreference = "Stop"
$src = Join-Path $PWD "nome.msi"
$cfg = "x" * 130
$lungo = "C:\Users\$env:USERNAME\Downloads"; New-Item -ItemType Directory -Force $lungo | Out-Null
function Caso($t, $a) {
  Add-Content C:\nome.log "== $t"
  $p = Start-Process msiexec.exe -ArgumentList $a -Wait -PassThru
  Add-Content C:\nome.log "   codice $($p.ExitCode)"
}
$a = "$lungo\Prova-licensed-AAAA$cfg.msi"; $b = "$lungo\Prova-licensed-BBBB$cfg (1).msi"; $c = "$lungo\Prova - Copia.msi"
Copy-Item $src $a; Copy-Item $src $b; Copy-Item $src $c
Caso "prima installazione, /qn" "/i `"$a`" /qn"
Caso "stesso MSI, nome diverso, /qn" "/i `"$b`" /qn"
Caso "stesso MSI, nome diverso, /qb come il doppio clic" "/i `"$b`" /qb"
Caso "stesso MSI, REINSTALL=ALL REINSTALLMODE=vomus" "/i `"$c`" REINSTALL=ALL REINSTALLMODE=vomus /qn"
Caso "stesso MSI con FMSEDE" "/i `"$a`" FMSEDE=riga /qn"
Caso "riparazione dal codice prodotto" "/fomus {11111111-1111-4111-8111-111111111111} /qn"
Caso "disinstallazione dal codice prodotto" "/x {11111111-1111-4111-8111-111111111111} /qn"
Caso "installazione pulita col (1)" "/i `"$b`" /qn"
Caso "disinstallazione dal file" "/x `"$a`" /qn"
# come SYSTEM (Intune, GPO, RMM)
$az = New-ScheduledTaskAction -Execute msiexec.exe -Argument "/i `"$a`" /qn"
Add-Content C:\nome.log "== come SYSTEM"
Register-ScheduledTask -TaskName provasys -Action $az -User SYSTEM -RunLevel Highest | Out-Null; Start-ScheduledTask provasys
Start-Sleep 25
# percorso oltre 260 caratteri
$l = "$lungo\Prova-licensed-" + ("y" * 225) + ".msi"; try { Copy-Item $src "\\?\$l"; Caso "percorso di $($l.Length) caratteri" "/i `"$l`" /qn" } catch { Add-Content C:\nome.log "percorso di $($l.Length): $($_.Exception.Message)" }
Get-Content C:\nome.log
