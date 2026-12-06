# Detached silent reinstall of Switch Console (survives shell restarts).
$ErrorActionPreference = 'Continue'
$log = 'C:\Users\charn\Projects\switch-console\install.log'
"START=$((Get-Date -Format o))" | Set-Content -Path $log -Encoding UTF8
taskkill /F /IM "Switch Console.exe" 2>$null | Out-Null
Start-Sleep -Seconds 2
$exe = 'C:\Users\charn\Projects\switch-console\console\apps\switch-console-desktop\release\switch-console-x64.exe'
$p = Start-Process -FilePath $exe -ArgumentList '/S' -PassThru
$p.WaitForExit(600000) | Out-Null
"INSTALLER_EXITED=$($p.HasExited) CODE=$(if ($p.HasExited) { $p.ExitCode } else { 'timeout' })" | Add-Content -Path $log -Encoding UTF8
if (-not $p.HasExited) { Stop-Process -Id $p.Id -Force -ErrorAction SilentlyContinue }
$asar = "$env:LOCALAPPDATA\Programs\Switch Console\resources\app.asar"
"ASAR_EXISTS=$(Test-Path $asar)" | Add-Content -Path $log -Encoding UTF8
if (Test-Path $asar) { "ASAR_MB=$([math]::Round((Get-Item $asar).Length/1MB,1))" | Add-Content -Path $log -Encoding UTF8 }
"END=$((Get-Date -Format o))" | Add-Content -Path $log -Encoding UTF8
