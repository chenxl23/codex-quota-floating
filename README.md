# Codex Quota Floating Window

A small Windows floating widget that shows remaining Codex usage for the 5-hour and weekly windows.

It reads usage from the local Codex app-server protocol, displays a compact always-on-top widget, and can auto-open when the Codex desktop app starts. When Codex exits, the monitor closes the widget too.

## Features

- Shows 5-hour and weekly remaining usage percentages.
- Shows each window's local reset time.
- Uses a compact draggable floating UI designed to sit under a Codex pet.
- Auto-starts when Codex desktop starts.
- Auto-closes when Codex desktop exits.
- Avoids storing auth tokens or calling private web endpoints directly.

## Requirements

- Windows
- Codex desktop app
- Codex CLI available as `codex`
- Node.js available as `node`

## Install

Run PowerShell from this folder:

```powershell
.\install.ps1
```

The installer creates a scheduled task named `CodexQuotaFloatingMonitor`. The task starts at Windows logon and waits for the Codex desktop app to run.

## Uninstall

```powershell
.\uninstall.ps1
```

## Manual Launch

```powershell
powershell.exe -STA -NoProfile -ExecutionPolicy Bypass -File .\codex-quota-floating.ps1
```

Or double-click:

```text
launch-codex-quota-floating.vbs
```

## Notes

- The widget uses a lock file under `%TEMP%` to avoid duplicate windows.
- Logs are written beside the scripts and ignored by Git.
- `codex-quota-read.js` uses `codex app-server` and the `account/rateLimits/read` method.
