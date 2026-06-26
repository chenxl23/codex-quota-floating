$ErrorActionPreference = "Stop"

$taskName = "CodexQuotaFloatingMonitor"
$scriptPath = Join-Path $PSScriptRoot "codex-quota-monitor.ps1"

if (-not (Get-Command node -ErrorAction SilentlyContinue)) {
    throw "Node.js is required because codex-quota-read.js queries the Codex app-server."
}

if (-not (Get-Command codex -ErrorAction SilentlyContinue)) {
    throw "Codex CLI is required and must be available on PATH."
}

$action = New-ScheduledTaskAction `
    -Execute "powershell.exe" `
    -Argument "-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File `"$scriptPath`""

$trigger = New-ScheduledTaskTrigger -AtLogOn -User $env:USERNAME
$settings = New-ScheduledTaskSettingsSet `
    -AllowStartIfOnBatteries `
    -DontStopIfGoingOnBatteries `
    -MultipleInstances IgnoreNew `
    -ExecutionTimeLimit ([TimeSpan]::Zero)

Register-ScheduledTask `
    -TaskName $taskName `
    -Action $action `
    -Trigger $trigger `
    -Settings $settings `
    -Description "Starts the Codex usage floating window when Codex desktop is running." `
    -Force | Out-Null

Start-ScheduledTask -TaskName $taskName
Write-Host "Installed and started $taskName."
