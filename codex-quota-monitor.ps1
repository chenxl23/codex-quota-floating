$ErrorActionPreference = "Continue"

$scriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$floatingScript = Join-Path $scriptDir "codex-quota-floating.ps1"
$logPath = Join-Path $scriptDir "codex-quota-monitor.log"
$lockPath = Join-Path $env:TEMP "codex-quota-floating.lock"
$codexWasRunning = $false

function Write-MonitorLog {
    param([string]$Message)
    try {
        $stamp = Get-Date -Format "yyyy-MM-dd HH:mm:ss"
        Add-Content -Path $logPath -Value "[$stamp] $Message" -Encoding UTF8
    } catch {}
}

function Test-CodexDesktopRunning {
    try {
        $processes = Get-CimInstance Win32_Process -Filter "Name = 'Codex.exe'" -ErrorAction SilentlyContinue
        foreach ($process in $processes) {
            if ($process.ExecutablePath -and $process.ExecutablePath -like "*OpenAI.Codex_*") {
                return $true
            }
        }
    } catch {}
    return $false
}

function Start-FloatingWindow {
    try {
        $args = "-STA -NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File `"$floatingScript`""
        Start-Process -FilePath "powershell.exe" -ArgumentList $args -WindowStyle Hidden
    } catch {
        Write-MonitorLog "launch failed: $($_.Exception.Message)"
    }
}

function Stop-FloatingWindow {
    try {
        if (Test-Path $lockPath) {
            $pidText = Get-Content $lockPath -ErrorAction SilentlyContinue | Select-Object -First 1
            if ($pidText -match '^\d+$') {
                $floating = Get-Process -Id ([int]$pidText) -ErrorAction SilentlyContinue
                if ($floating) {
                    Write-MonitorLog "Codex exited; closing floating window $pidText"
                    Stop-Process -Id ([int]$pidText) -Force -ErrorAction SilentlyContinue
                }
            }
            Remove-Item $lockPath -Force -ErrorAction SilentlyContinue
        }
    } catch {
        Write-MonitorLog "close failed: $($_.Exception.Message)"
    }
}

Write-MonitorLog "monitor started"

while ($true) {
    $codexRunning = Test-CodexDesktopRunning

    if ($codexRunning -and -not $codexWasRunning) {
        Write-MonitorLog "Codex detected; launching floating window"
        Start-FloatingWindow
    }

    if (-not $codexRunning -and $codexWasRunning) {
        Stop-FloatingWindow
    }

    $codexWasRunning = $codexRunning
    Start-Sleep -Seconds 5
}
