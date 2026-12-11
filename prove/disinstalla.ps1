# Diagnosi: cosa fa «FastmediaAssistenza.exe --uninstall» (lavoro 59)
$ProgressPreference = "SilentlyContinue"
$fm = Join-Path $env:TEMP "fm.exe"
Invoke-WebRequest "https://github.com/SimoneCalamita20/fastmedia-client/releases/download/v1.5.3-fm2/FastmediaAssistenza.exe" -OutFile $fm -UseBasicParsing
$exe = Join-Path $env:ProgramFiles "FastmediaAssistenza\FastmediaAssistenza.exe"
$p = Start-Process $fm "--silent-install" -PassThru
for ($i = 0; $i -lt 60; $i++) { Start-Sleep 2; if ($p.HasExited -and (Get-Service FastmediaAssistenza -EA SilentlyContinue).Status -eq "Running") { break } }
Write-Host "installato: $(Test-Path $exe) servizio: $((Get-Service FastmediaAssistenza -EA SilentlyContinue).Status)"
Get-ItemProperty "HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\FastmediaAssistenza" -EA SilentlyContinue | Select-Object DisplayName, UninstallString, InstallLocation, WindowsInstaller | Format-List | Out-String | Write-Host
foreach ($modo in @("start", "attesa")) {
  if ($modo -eq "start") { $q = Start-Process -FilePath $exe -ArgumentList "--uninstall" -PassThru; $null = $q.WaitForExit(120000); Write-Host "uscita: $($q.ExitCode)" }
  for ($i = 0; $i -lt 15; $i++) {
    Start-Sleep 4
    $pr = @(Get-CimInstance Win32_Process | Where-Object { $_.Name -match 'Fastmedia|cmd|rustdesk' } | ForEach-Object { "$($_.Name) $($_.CommandLine)" })
    Write-Host "[$modo $i] programma: $(Test-Path $exe) servizio: $((Get-Service FastmediaAssistenza -EA SilentlyContinue).Status) processi: $($pr -join ' || ')"
    if (-not (Test-Path $exe)) { break }
  }
  if (-not (Test-Path $exe)) { break }
}
foreach ($d in @("$env:APPDATA\FastmediaAssistenza\log", "$env:windir\ServiceProfiles\LocalService\AppData\Roaming\FastmediaAssistenza\log")) {
  Get-ChildItem $d -Recurse -File -EA SilentlyContinue | ForEach-Object { Write-Host "== $($_.FullName)"; Get-Content $_.FullName -Tail 25 | ForEach-Object { Write-Host "   $_" } }
}
Get-ChildItem $env:TEMP -Filter "*uninstall*" -EA SilentlyContinue | ForEach-Object { Write-Host "== $($_.FullName)"; Get-Content $_.FullName -EA SilentlyContinue | Write-Host }
