# Detached MSI install of Switch Console (survives shell restarts).
$ErrorActionPreference = 'Continue'
$log = 'C:\Users\charn\Projects\switch-console\install-msi.log'
"START=$((Get-Date -Format o))" | Set-Content -Path $log -Encoding UTF8
taskkill /F /IM "Switch Console.exe" 2>$null | Out-Null
Start-Sleep -Seconds 3
$msi = 'C:\Users\charn\Projects\switch-console\console\apps\switch-console-desktop\release\switch-console-x64.msi'
$msilog = 'C:\Users\charn\Projects\switch-console\.tmp-build\msi-install.log'
$p = Start-Process -FilePath 'msiexec.exe' -ArgumentList "/i `"$msi`" /qn /norestart /L*v `"$msilog`"" -PassThru -Wait
"MSI_EXIT=$($p.ExitCode)" | Add-Content -Path $log -Encoding UTF8
$asar = "$env:LOCALAPPDATA\Programs\Switch Console\resources\app.asar"
"ASAR_EXISTS=$(Test-Path $asar)" | Add-Content -Path $log -Encoding UTF8
if (Test-Path $asar) { $i = Get-Item $asar; "ASAR_MB=$([math]::Round($i.Length/1MB,1)) TIME=$($i.LastWriteTime)" | Add-Content -Path $log -Encoding UTF8 }
"WATCHER_NODE=$(Test-Path "$env:LOCALAPPDATA\Programs\Switch Console\resources\app.asar.unpacked\node_modules\@parcel\watcher\build\Release\watcher.node")" | Add-Content -Path $log -Encoding UTF8
"END=$((Get-Date -Format o))" | Add-Content -Path $log -Encoding UTF8
exit $p.ExitCode
