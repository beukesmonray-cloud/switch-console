# Detached builder for the local-server bundle (survives opencode shell restarts).
# Retries the bundle script on transient network failures (ECONNRESET etc.).
# Exits 0 on ANY normal completion so Task Scheduler only restarts on abnormal kills.
$ErrorActionPreference = 'Continue'
$env:PATH = "$env:LOCALAPPDATA\node24;$env:PATH"
$env:SWITCHDASH_SKIP_ELECTRON_REBUILD = '1'
# Flaky Wi-Fi: uv's default 30s HTTP timeout aborts wheel downloads mid-extraction.
$env:UV_HTTP_TIMEOUT = '300'
$env:UV_CONCURRENT_DOWNLOADS = '4'
$wt = 'C:\Users\charn\Projects\switch-console\.tmp-build'
New-Item -ItemType Directory -Force -Path $wt | Out-Null
$env:TEMP = $wt
$env:TMP = $wt
Set-Location 'C:\Users\charn\Projects\switch-console\console\apps\switch-console-desktop'
$log = 'C:\Users\charn\Projects\switch-console\localserver5.log'
$attemptLog = 'C:\Users\charn\Projects\switch-console\localserver5-attempt.log'
"START=$((Get-Date -Format o))" | Set-Content -Path $log -Encoding UTF8
$exit = 1
for ($i = 1; $i -le 5; $i++) {
  # clean stale work dirs from the previous attempt
  Get-ChildItem $wt -Filter 'switch-local-server-bundle-*' -ErrorAction SilentlyContinue |
    Remove-Item -Recurse -Force -ErrorAction SilentlyContinue
  "=== ATTEMPT $i at $(Get-Date -Format o) ===" | Add-Content -Path $log -Encoding UTF8
  node scripts/build-local-server-bundle.mjs *>> $attemptLog
  $exit = $LASTEXITCODE
  $attemptTail = ''
  if (Test-Path $attemptLog) {
    $attemptTail = (Get-Content $attemptLog -Tail 40) -join "`n"
    Add-Content -Path $log -Value $attemptTail -Encoding UTF8
    Remove-Item $attemptLog -Force
  }
  "ATTEMPT_${i}_EXIT=$exit" | Add-Content -Path $log -Encoding UTF8
  if ($exit -eq 0) { break }
  if ($attemptTail -notmatch 'ECONNRESET|ETIMEDOUT|EAI_AGAIN|fetch failed|socket hang up|HTTP 5|HTTP 429|network timeout|Failed to download|Failed to extract|I/O operation failed|UND_ERR') {
    "NON_NETWORK_FAILURE - not retrying" | Add-Content -Path $log -Encoding UTF8
    break
  }
  Start-Sleep -Seconds 20
}
"LS5_EXIT=$exit" | Add-Content -Path $log -Encoding UTF8
"END=$((Get-Date -Format o))" | Add-Content -Path $log -Encoding UTF8
# Exit 0 regardless: external kills (0xC000013A) are what Task Scheduler should restart on.
exit 0
