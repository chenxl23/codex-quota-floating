$ErrorActionPreference = "Continue"

$taskName = "CodexQuotaFloatingMonitor"
$lockPath = Join-Path $env:TEMP "codex-quota-floating.lock"

Stop-ScheduledTask -TaskName $taskName -ErrorAction SilentlyContinue
Unregister-ScheduledTask -TaskName $taskName -Confirm:$false -ErrorAction SilentlyContinue

if (Test-Path $lockPath) {
    $pidText = Get-Content $lockPath -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($pidText -match '^\d+$') {
        Stop-Process -Id ([int]$pidText) -Force -ErrorAction SilentlyContinue
    }
    Remove-Item $lockPath -Force -ErrorAction SilentlyContinue
}

Write-Host "Uninstalled $taskName."
