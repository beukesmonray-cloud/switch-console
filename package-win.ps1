# Detached electron-builder packaging (survives opencode shell restarts).
# Retries electron-builder on failure; propagates non-zero exit so Task
# Scheduler's restart-on-failure also covers abnormal kills of this wrapper.
$ErrorActionPreference = 'Continue'
$env:PATH = "$env:LOCALAPPDATA\node24;$env:PATH"
$env:SWITCHDASH_SKIP_ELECTRON_REBUILD = '1'
$env:ELECTRON_BUILDER_CACHE = 'C:\Users\charn\Projects\switch-console\.tmp-build\eb-cache'
$wt = 'C:\Users\charn\Projects\switch-console\.tmp-build'
New-Item -ItemType Directory -Force -Path $wt | Out-Null
New-Item -ItemType Directory -Force -Path $env:ELECTRON_BUILDER_CACHE | Out-Null
$env:TEMP = $wt
$env:TMP = $wt
Set-Location 'C:\Users\charn\Projects\switch-console\console\apps\switch-console-desktop'
$log = 'C:\Users\charn\Projects\switch-console\package-win3.log'
"START=$((Get-Date -Format o))" | Set-Content -Path $log -Encoding UTF8
$exit = 1
for ($i = 1; $i -le 3; $i++) {
  "=== PKG ATTEMPT $i at $(Get-Date -Format o) ===" | Add-Content -Path $log -Encoding UTF8
  & 'C:\Users\charn\Projects\switch-console\console\node_modules\.bin\electron-builder.cmd' --win --publish never --config electron-builder.config.ts *>> $log
  $exit = $LASTEXITCODE
  "PKG_ATTEMPT_${i}_EXIT=$exit" | Add-Content -Path $log -Encoding UTF8
  if ($exit -eq 0) { break }
  Start-Sleep -Seconds 15
}
"PKG_EXIT=$exit" | Add-Content -Path $log -Encoding UTF8
"END=$((Get-Date -Format o))" | Add-Content -Path $log -Encoding UTF8
exit $exit
