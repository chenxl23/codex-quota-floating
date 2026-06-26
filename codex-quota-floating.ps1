Add-Type -AssemblyName System.Drawing
Add-Type -AssemblyName System.Windows.Forms

$ErrorActionPreference = "Continue"

$helperPath = Join-Path $PSScriptRoot "codex-quota-read.js"
$logPath = Join-Path $PSScriptRoot "codex-quota-floating.log"
$lockPath = Join-Path $env:TEMP "codex-quota-floating.lock"
$dragging = $false
$dragOffset = New-Object System.Drawing.Point 0, 0
$lastPayload = $null

function Write-QuotaLog {
    param([string]$Message)
    try {
        $stamp = Get-Date -Format "yyyy-MM-dd HH:mm:ss"
        Add-Content -Path $logPath -Value "[$stamp] $Message" -Encoding UTF8
    } catch {}
}

try {
    if (Test-Path $lockPath) {
        $pidText = Get-Content $lockPath -ErrorAction SilentlyContinue | Select-Object -First 1
        if ($pidText -match '^\d+$') {
            $existing = Get-Process -Id ([int]$pidText) -ErrorAction SilentlyContinue
            if ($existing) {
                Write-QuotaLog "existing floating window detected: $pidText"
                exit 0
            }
        }
    }
    Set-Content -Path $lockPath -Value $PID -Encoding ASCII
} catch {}

function Convert-ResetTime {
    param([object]$UnixSeconds)
    if ($null -eq $UnixSeconds) { return "--:--" }

    try {
        return [DateTimeOffset]::FromUnixTimeSeconds([int64]$UnixSeconds).ToLocalTime().ToString("HH:mm")
    } catch {
        return "--:--"
    }
}

function Set-BarValue {
    param(
        [System.Windows.Forms.Panel]$Fill,
        [System.Windows.Forms.Label]$ValueLabel,
        [int]$Remaining
    )

    $safe = [Math]::Max(0, [Math]::Min(100, $Remaining))
    $Fill.Width = [int]([Math]::Round(1.82 * $safe))
    $ValueLabel.Text = "$safe%"
}

function Read-CodexQuota {
    $psi = New-Object System.Diagnostics.ProcessStartInfo
    $psi.FileName = "node"
    $psi.Arguments = "`"$helperPath`""
    $psi.UseShellExecute = $false
    $psi.RedirectStandardOutput = $true
    $psi.RedirectStandardError = $true
    $psi.CreateNoWindow = $true

    $process = New-Object System.Diagnostics.Process
    $process.StartInfo = $psi

    try {
        [void]$process.Start()
        if (-not $process.WaitForExit(30000)) {
            try { $process.Kill() } catch {}
            Write-QuotaLog "node helper timed out"
            return $null
        }

        $output = $process.StandardOutput.ReadToEnd()
        $errorOutput = $process.StandardError.ReadToEnd()

        if (-not [string]::IsNullOrWhiteSpace($errorOutput)) {
            Write-QuotaLog "stderr: $errorOutput"
        }
        if ([string]::IsNullOrWhiteSpace($output)) {
            Write-QuotaLog "empty helper output"
            return $null
        }

        Write-QuotaLog "helper output: $output"
        return ($output | ConvertFrom-Json)
    } catch {
        Write-QuotaLog "refresh exception: $($_.Exception.Message)"
        return $null
    } finally {
        try { $process.Dispose() } catch {}
    }
}

function Refresh-Quota {
    $subtitleLabel.Text = "refreshing..."
    [System.Windows.Forms.Application]::DoEvents()

    $payload = Read-CodexQuota
    if ($null -eq $payload -or -not $payload.ok) {
        $subtitleLabel.Text = "usage unavailable"
        $tooltip.SetToolTip($form, "Could not read Codex usage. See codex-quota-floating.log.")
        return
    }

    $script:lastPayload = $payload

    $primaryRemaining = if ($payload.primary) { [int]$payload.primary.remainingPercent } else { 0 }
    $secondaryRemaining = if ($payload.secondary) { [int]$payload.secondary.remainingPercent } else { 0 }
    $primaryReset = if ($payload.primary) { Convert-ResetTime $payload.primary.resetsAt } else { "--:--" }
    $secondaryReset = if ($payload.secondary) { Convert-ResetTime $payload.secondary.resetsAt } else { "--:--" }

    Set-BarValue $bar5Fill $value5Label $primaryRemaining
    Set-BarValue $barWeekFill $valueWeekLabel $secondaryRemaining
    $reset5Label.Text = "reset $primaryReset"
    $resetWeekLabel.Text = "reset $secondaryReset"
    $subtitleLabel.Text = "plan $($payload.planType) | updated $(Get-Date -Format 'HH:mm')"
    $tooltip.SetToolTip($form, "Drag to place under your Codex pet. Double-click or press R to refresh.")
}

function Add-Label {
    param(
        [string]$Text,
        [int]$X,
        [int]$Y,
        [int]$W,
        [int]$H,
        [float]$Size,
        [System.Drawing.Color]$Color,
        [System.Drawing.FontStyle]$Style = [System.Drawing.FontStyle]::Regular
    )
    $label = New-Object System.Windows.Forms.Label
    $label.AutoSize = $false
    $label.Location = New-Object System.Drawing.Point $X, $Y
    $label.Size = New-Object System.Drawing.Size $W, $H
    $label.Font = New-Object System.Drawing.Font "Segoe UI", $Size, $Style
    $label.ForeColor = $Color
    $label.BackColor = [System.Drawing.Color]::Transparent
    $label.Text = $Text
    $label.TextAlign = [System.Drawing.ContentAlignment]::MiddleLeft
    $form.Controls.Add($label)
    return $label
}

function Add-Bar {
    param([int]$X, [int]$Y, [System.Drawing.Color]$Color)

    $track = New-Object System.Windows.Forms.Panel
    $track.Location = New-Object System.Drawing.Point $X, $Y
    $track.Size = New-Object System.Drawing.Size 182, 7
    $track.BackColor = [System.Drawing.Color]::FromArgb(47, 55, 67)
    $form.Controls.Add($track)

    $fill = New-Object System.Windows.Forms.Panel
    $fill.Location = New-Object System.Drawing.Point 0, 0
    $fill.Size = New-Object System.Drawing.Size 0, 7
    $fill.BackColor = $Color
    $track.Controls.Add($fill)

    return $fill
}

Write-QuotaLog "starting floating window"

$form = New-Object System.Windows.Forms.Form
$form.Text = "Codex Usage"
$form.FormBorderStyle = [System.Windows.Forms.FormBorderStyle]::None
$form.StartPosition = [System.Windows.Forms.FormStartPosition]::Manual
$form.Size = New-Object System.Drawing.Size 292, 144
$form.TopMost = $true
$form.ShowInTaskbar = $false
$form.BackColor = [System.Drawing.Color]::FromArgb(22, 24, 29)
$form.Opacity = 0.96

$screen = [System.Windows.Forms.Screen]::FromPoint([System.Windows.Forms.Cursor]::Position).WorkingArea
$x = [Math]::Min([Math]::Max($screen.Left + 20, [System.Windows.Forms.Cursor]::Position.X + 22), $screen.Right - $form.Width - 20)
$y = [Math]::Min([Math]::Max($screen.Top + 20, [System.Windows.Forms.Cursor]::Position.Y + 22), $screen.Bottom - $form.Height - 20)
$form.Location = New-Object System.Drawing.Point $x, $y

$path = New-Object System.Drawing.Drawing2D.GraphicsPath
$radius = 18
$rect = New-Object System.Drawing.Rectangle 0, 0, $form.Width, $form.Height
$path.AddArc($rect.X, $rect.Y, $radius, $radius, 180, 90)
$path.AddArc($rect.Right - $radius, $rect.Y, $radius, $radius, 270, 90)
$path.AddArc($rect.Right - $radius, $rect.Bottom - $radius, $radius, $radius, 0, 90)
$path.AddArc($rect.X, $rect.Bottom - $radius, $radius, $radius, 90, 90)
$path.CloseAllFigures()
$form.Region = New-Object System.Drawing.Region $path

$form.Add_Paint({
    param($sender, $event)
    $g = $event.Graphics
    $g.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::AntiAlias
    $accent = New-Object System.Drawing.SolidBrush ([System.Drawing.Color]::FromArgb(125, 211, 252))
    $g.FillRectangle($accent, 0, 0, 4, $form.Height)
    $accent.Dispose()
})

$titleLabel = Add-Label "Codex usage" 16 10 150 22 10.5 ([System.Drawing.Color]::FromArgb(248, 250, 252)) ([System.Drawing.FontStyle]::Bold)
$subtitleLabel = Add-Label "starting..." 16 31 215 18 8.2 ([System.Drawing.Color]::FromArgb(148, 163, 184))

$row5Label = Add-Label "5h" 16 60 28 18 9.5 ([System.Drawing.Color]::FromArgb(226, 232, 240)) ([System.Drawing.FontStyle]::Bold)
$value5Label = Add-Label "--%" 52 57 46 22 12.0 ([System.Drawing.Color]::FromArgb(125, 211, 252)) ([System.Drawing.FontStyle]::Bold)
$reset5Label = Add-Label "reset --:--" 102 59 120 18 8.0 ([System.Drawing.Color]::FromArgb(148, 163, 184))
$bar5Fill = Add-Bar 52 82 ([System.Drawing.Color]::FromArgb(125, 211, 252))

$rowWeekLabel = Add-Label "week" 16 101 36 18 9.2 ([System.Drawing.Color]::FromArgb(226, 232, 240)) ([System.Drawing.FontStyle]::Bold)
$valueWeekLabel = Add-Label "--%" 52 98 46 22 12.0 ([System.Drawing.Color]::FromArgb(167, 139, 250)) ([System.Drawing.FontStyle]::Bold)
$resetWeekLabel = Add-Label "reset --:--" 102 100 120 18 8.0 ([System.Drawing.Color]::FromArgb(148, 163, 184))
$barWeekFill = Add-Bar 52 123 ([System.Drawing.Color]::FromArgb(167, 139, 250))

$refreshButton = New-Object System.Windows.Forms.Label
$refreshButton.AutoSize = $false
$refreshButton.Location = New-Object System.Drawing.Point 232, 13
$refreshButton.Size = New-Object System.Drawing.Size 22, 22
$refreshButton.Text = "R"
$refreshButton.Font = New-Object System.Drawing.Font "Segoe UI", 8.5, ([System.Drawing.FontStyle]::Bold)
$refreshButton.ForeColor = [System.Drawing.Color]::FromArgb(125, 211, 252)
$refreshButton.BackColor = [System.Drawing.Color]::FromArgb(38, 43, 52)
$refreshButton.TextAlign = [System.Drawing.ContentAlignment]::MiddleCenter
$refreshButton.Cursor = [System.Windows.Forms.Cursors]::Hand
$refreshButton.Add_Click({ Refresh-Quota })
$form.Controls.Add($refreshButton)

$closeButton = New-Object System.Windows.Forms.Label
$closeButton.AutoSize = $false
$closeButton.Location = New-Object System.Drawing.Point 260, 13
$closeButton.Size = New-Object System.Drawing.Size 22, 22
$closeButton.Text = "x"
$closeButton.Font = New-Object System.Drawing.Font "Segoe UI", 8.5, ([System.Drawing.FontStyle]::Bold)
$closeButton.ForeColor = [System.Drawing.Color]::FromArgb(203, 213, 225)
$closeButton.BackColor = [System.Drawing.Color]::FromArgb(38, 43, 52)
$closeButton.TextAlign = [System.Drawing.ContentAlignment]::MiddleCenter
$closeButton.Cursor = [System.Windows.Forms.Cursors]::Hand
$closeButton.Add_Click({ $form.Close() })
$form.Controls.Add($closeButton)

$tooltip = New-Object System.Windows.Forms.ToolTip
$tooltip.SetToolTip($refreshButton, "Refresh")
$tooltip.SetToolTip($closeButton, "Close")

$dragStart = {
    param($sender, $event)
    if ($event.Button -eq [System.Windows.Forms.MouseButtons]::Left) {
        $script:dragging = $true
        $script:dragOffset = New-Object System.Drawing.Point $event.X, $event.Y
    }
}
$dragMove = {
    param($sender, $event)
    if ($script:dragging) {
        $cursor = [System.Windows.Forms.Cursor]::Position
        $form.Location = New-Object System.Drawing.Point ($cursor.X - $script:dragOffset.X), ($cursor.Y - $script:dragOffset.Y)
    }
}
$dragEnd = { $script:dragging = $false }

foreach ($control in @($form, $titleLabel, $subtitleLabel, $row5Label, $value5Label, $reset5Label, $rowWeekLabel, $valueWeekLabel, $resetWeekLabel)) {
    $control.Add_MouseDown($dragStart)
    $control.Add_MouseMove($dragMove)
    $control.Add_MouseUp($dragEnd)
    $control.Add_DoubleClick({ Refresh-Quota })
}

$timer = New-Object System.Windows.Forms.Timer
$timer.Interval = 300000
$timer.Add_Tick({ Refresh-Quota })
$timer.Start()

$form.Add_Shown({ Refresh-Quota })
$form.Add_FormClosed({
    Write-QuotaLog "window closed"
    try { Remove-Item $lockPath -Force -ErrorAction SilentlyContinue } catch {}
    $timer.Stop()
    $timer.Dispose()
})

[System.Windows.Forms.Application]::EnableVisualStyles()
[System.Windows.Forms.Application]::Run($form)
