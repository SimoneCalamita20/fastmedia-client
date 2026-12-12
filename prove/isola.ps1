# Isola il runner dalla produzione: FastmediaAssistenza ha dentro rustdesk.fastmedia.it, quindi ogni runner che lo apre
# si registrerebbe sul server vero (12/12/2026: PC finti «runnervm...» in console). E' il PRIMO passo di ogni job che
# installa o apre il programma. Se l'isolamento non riesce il job si ferma qui.
$ErrorActionPreference = "Stop"; $ProgressPreference = "SilentlyContinue"
$nomi = @("rustdesk.fastmedia.it", "support.fastmedia.it", "hub.fastmedia.it")
# indirizzi veri, letti prima di cambiare il file hosts: si bloccano anche quelli (qualcosa potrebbe usarli direttamente)
$veri = @()
foreach ($n in $nomi) { try { $veri += @([Net.Dns]::GetHostAddresses($n) | ForEach-Object { $_.IPAddressToString }) } catch {} }
$veri = @($veri | Where-Object { -not [Net.IPAddress]::IsLoopback([Net.IPAddress]$_) } | Sort-Object -Unique)
if (-not $veri.Count) { throw "ISOLAMENTO: indirizzi veri non trovati, non posso bloccarli" }
# 1. nomi verso questo stesso runner, IPv4 e IPv6
$hosts = "$env:windir\System32\drivers\etc\hosts"
$righe = "`r`n" + (($nomi | ForEach-Object { "127.0.0.1 $_`r`n::1 $_" }) -join "`r`n") + "`r`n"
[IO.File]::AppendAllText($hosts, $righe, [Text.Encoding]::ASCII)
Clear-DnsClientCache; & ipconfig /flushdns | Out-Null
# 2. indirizzi veri: instradati sul loopback, cosi' non esce niente (TCP e UDP)
$lo = (Get-NetIPInterface -AddressFamily IPv4 | Where-Object { $_.InterfaceAlias -like "Loopback*" } | Select-Object -First 1).InterfaceIndex
foreach ($ip in $veri) {
  if ($ip -like "*:*") { New-NetRoute -DestinationPrefix "$ip/128" -InterfaceIndex $lo -NextHop "::" -PolicyStore ActiveStore | Out-Null }
  else { New-NetRoute -DestinationPrefix "$ip/32" -InterfaceIndex $lo -NextHop "0.0.0.0" -PolicyStore ActiveStore | Out-Null }
}
# 3. controllo: se un nome va ancora fuori, o un indirizzo vero ha ancora una strada verso la rete, il job si ferma
foreach ($n in $nomi) {
  $a = @([Net.Dns]::GetHostAddresses($n))
  $fuori = @($a | Where-Object { -not [Net.IPAddress]::IsLoopback($_) })
  if (-not $a.Count -or $fuori.Count) { throw "ISOLAMENTO NON RIUSCITO: $n si risolve in $($a -join ', ')" }
}
foreach ($ip in $veri) {
  $r = Find-NetRoute -RemoteIPAddress $ip | Where-Object { $_.DestinationPrefix }
  if (-not $r -or @($r | Where-Object { $_.InterfaceIndex -ne $lo }).Count) { throw "ISOLAMENTO NON RIUSCITO: un indirizzo vero esce ancora dalla rete" }
}
# 4. sulle porte di RustDesk e https di questo runner non deve rispondere niente (la console finta usa la 8800)
$p = @(Get-NetTCPConnection -State Listen -ErrorAction SilentlyContinue | Where-Object { @(443, 8443, 21114, 21115, 21116, 21117) -contains $_.LocalPort })
if ($p.Count) { throw "ISOLAMENTO: su questo runner risponde gia' la porta $($p[0].LocalPort)" }
Write-Host "Runner isolato dalla produzione: $($nomi -join ', ') -> loopback; bloccati $($veri.Count) indirizzi veri."
