---
name: terminal-alert
description: >
  Sets up Windows toast notifications and taskbar flashing for Claude Code CLI.
  Use this skill when the user wants Claude Code to visually alert them on Windows
  10/11 — flashing taskbar icon and showing toast notifications — whenever Claude
  is waiting for input or requesting permission. Also use when setting up a new
  Windows device with the same notification behavior.
---

# Terminal Alert Setup (Windows)

Sets up a global Claude Code hook system that makes Alacritty (or any terminal)
flash its taskbar icon and show Windows 10/11 toast notifications when Claude
Code needs user attention. Supports Alacritty, Windows Terminal, ConEmu, and
any terminal whose process name is known.

## One-shot setup

Run all steps in order. The skill is idempotent — re-running it on a device
that already has terminal-alert set up will only update what's missing.

## Instructions

### Step 1: Check PowerShell and BurntToast

PowerShell 5.1+ is included with Windows 10/11. BurntToast may need installing.

```powershell
# Check BurntToast is available (install if missing)
if (-not (Get-Module -ListAvailable -Name BurntToast)) {
    Install-Module -Name BurntToast -Force -SkipPublisherCheck -Scope CurrentUser
}
Import-Module BurntToast -ErrorAction Stop
Write-Host "BurntToast ready"
```

### Step 2: Deploy the notification script

Copy the bundled PowerShell script to the user's global Claude Code scripts
directory. The script does three things:

1. **Focus detection** — checks if the terminal window is currently focused;
   skips everything if the user is already looking at it (no false positives)
2. **Taskbar flash** — uses `FlashWindowEx` with `FLASHW_TIMERNOFG` to flash
   continuously until the user focuses the terminal window
3. **Toast notification** — BurntToast `New-BurntToastNotification` with
   system sound, falling back to raw WinRT API, then to sound-only

```bash
mkdir -p ~/.claude/scripts
cp ~/.claude/skills/terminal-alert/scripts/terminal-alert.ps1 ~/.claude/scripts/terminal-alert.ps1
```

### Step 3: Merge hooks into settings.json

Run the bundled merge script. It preserves all existing settings — only adds
the `Notification` and `PermissionRequest` hooks if they aren't already present.

```powershell
& "$env:USERPROFILE\.claude\skills\terminal-alert\scripts\merge-hooks.ps1"
```

This adds two hook events to `~/.claude/settings.json`:

| Hook event | When it fires |
|---|---|
| `Notification` | Claude is waiting for input / sending an alert |
| `PermissionRequest` | Tool-approval or permission dialog is shown |

### Step 4: Verify

Run the notification script directly:

```powershell
powershell.exe -ExecutionPolicy Bypass -NoProfile `
  -File "$env:USERPROFILE\.claude\scripts\terminal-alert.ps1" `
  -Message "Terminal alert is set up!" -Verbose
```

Expected: a Windows toast appears ("Claude Code" / "Terminal alert is set up!")
and a system notification sound plays. If Alacritty is running but not focused,
its taskbar icon flashes orange.

**After verification**: the next time Claude Code in Alacritty fires a
`Notification` or `PermissionRequest` hook while the terminal is not focused,
you'll get the toast + flash.

### Troubleshooting

**No toast appears**: Run `New-BurntToastNotification -Text "Test"` in PowerShell
to trigger BurntToast's auto-registration (creates Start Menu shortcut with
AppUserModelID). Also check that Focus Assist / Quiet Hours aren't suppressing
notifications.

**Taskbar doesn't flash**: The script looks for processes named `alacritty`,
`WindowsTerminal`, `winterminal`, `ConEmu`, or `ConEmu64`. If your terminal
uses a different process name, edit line 60 and 113 of
`~/.claude/scripts/terminal-alert.ps1` to add it.

**Hook doesn't fire**: Check `~/.claude/settings.json` is valid JSON and the
`hooks` key has `Notification` and `PermissionRequest` entries. Restart the
Claude Code session after modifying settings.

### Manual usage

The script can also be called directly from any terminal or script:

```powershell
~\\.claude\\scripts\\terminal-alert.ps1 -Message "Your custom message"
```
