& {
  $ErrorActionPreference = 'Stop'; [Net.ServicePointManager]::SecurityProtocol = 'Tls12'
  $impronta = 'IMPRONTA'
  $giu = "$env:USERPROFILE\Downloads"; $msi = "$giu\Fastmedia-Assistenza.msi"
  if ((Get-FileHash $msi -Algorithm SHA256).Hash -ne $impronta) { Write-Host 'FERMO: il file scaricato non e'' quello della release.' -ForegroundColor Red; return }
  $m = [regex]::Match((Read-Host 'Incolla il comando dell''accesso diretto e premi Invio'), 'https?://[A-Za-z0-9.:-]+/w/([A-Za-z0-9_-]{24})(?![A-Za-z0-9_-])')
  if (-not $m.Success) { Write-Host 'FERMO: non e'' il comando dell''accesso diretto.' -ForegroundColor Red; return }
  try { $s = [string](Invoke-WebRequest -UseBasicParsing $m.Value).Content } catch { Write-Host "FERMO: la console non accetta il comando ($($_.Exception.Message)). Serve la conferma o la firma." -ForegroundColor Red; return }
  $c = [regex]::Match($s, '(?m)^\$cfg = ''([A-Za-z0-9_=-]+)''').Groups[1].Value.ToCharArray(); [array]::Reverse($c)
  $j = [Text.Encoding]::ASCII.GetString([Convert]::FromBase64String((-join $c).Replace('-', '+').Replace('_', '/'))) | ConvertFrom-Json
  $breve = { param($t) [byte]$t.Length; [Text.Encoding]::ASCII.GetBytes($t) }
  $segni = 97; if ($s -match '\$controllaConsole = \(\$true') { $segni += 16 }
  $corto = $j.api -ceq "https://$($j.host)"; if ($corto) { $segni += 128 }
  $b = @([byte]$segni) + [Convert]::FromBase64String($j.key) + @(& $breve $j.host)
  if (-not $corto) { $b += @(& $breve $j.api) }
  $b += [Convert]::FromBase64String($m.Groups[1].Value.Replace('-', '+').Replace('_', '/'))
  $b += [Security.Cryptography.SHA256]::Create().ComputeHash([byte[]]$b)[0..3]
  $global:sede = [Convert]::ToBase64String([byte[]]$b).TrimEnd('=').Replace('+', '-').Replace('/', '_')
  Copy-Item $msi "$giu\Fastmedia-Assistenza-Prova-licensed-$sede.msi" -Force
  Write-Host 'Pronto: in Download c''e'' il file Fastmedia-Assistenza-Prova-licensed-...' -ForegroundColor Green
}
