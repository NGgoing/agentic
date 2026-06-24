<#
.SYNOPSIS
    Alerts the user that Claude Code needs attention — flashes the Alacritty
    taskbar icon and shows a Windows 10 toast notification.
.DESCRIPTION
    Designed to be called from Claude Code hooks (Notification, Stop events).
    Detects whether Alacritty is currently focused. If it is, the script exits
    silently. Otherwise, it flashes the Alacritty taskbar icon and shows a
    Windows toast notification via BurntToast.
.PARAMETER Message
    The notification body text to display.
.EXAMPLE
    .\terminal-alert.ps1 -Message "Claude Code needs your attention"
.NOTES
    Requires BurntToast PowerShell module for toast notifications.
    Falls back gracefully if BurntToast is not available.
#>

[CmdletBinding()]
param(
    [string]$Message = "Claude Code needs your attention"
)

# ── ErrorAction: stop on unhandled errors so we don't block Claude ──────────
$ErrorActionPreference = "Stop"

# ── Helper: check if terminal window is currently focused ────────────────────
function Test-TerminalFocused {
    <#
    Returns $true if the target terminal process owns the foreground window.
    #>
    try {
        $code = @'
using System;
using System.Runtime.InteropServices;
public class TerminalAlert {
    [DllImport("user32.dll")]
    public static extern IntPtr GetForegroundWindow();

    [DllImport("user32.dll")]
    public static extern uint GetWindowThreadProcessId(IntPtr hWnd, out uint lpdwProcessId);

    public static uint? GetForegroundProcessId() {
        IntPtr fg = GetForegroundWindow();
        if (fg == IntPtr.Zero) return null;
        uint pid;
        GetWindowThreadProcessId(fg, out pid);
        return pid;
    }
}
'@
        if (-not ([System.Management.Automation.PSTypeName]'TerminalAlert').Type) {
            Add-Type -TypeDefinition $code -ErrorAction Stop
        }

        $fgPid = [TerminalAlert]::GetForegroundProcessId()
        if (-not $fgPid) { return $false }

        # Check against any terminal process we care about
        $terminalNames = @("alacritty", "WindowsTerminal", "winterminal", "ConEmu", "ConEmu64")
        foreach ($name in $terminalNames) {
            $proc = Get-Process -Name $name -ErrorAction SilentlyContinue | Select-Object -First 1
            if ($proc -and $proc.Id -eq $fgPid) {
                return $true
            }
        }
        return $false
    }
    catch {
        # If we can't determine focus, assume not focused (safer to notify)
        return $false
    }
}

# ── Helper: flash the Alacritty taskbar icon ─────────────────────────────────
function Invoke-TaskbarFlash {
    <#
    Flashes the target window's taskbar icon continuously until the user
    focuses it. Returns $true on success.
    #>
    try {
        $code = @'
using System;
using System.Runtime.InteropServices;
public class FlashWindow {
    [DllImport("user32.dll")]
    [return: MarshalAs(UnmanagedType.Bool)]
    public static extern bool FlashWindowEx(ref FLASHWINFO pwfi);

    [StructLayout(LayoutKind.Sequential)]
    public struct FLASHWINFO {
        public uint   cbSize;
        public IntPtr hwnd;
        public uint   dwFlags;
        public uint   uCount;
        public uint   dwTimeout;
    }

    // Flags
    public const uint FLASHW_STOP      = 0;
    public const uint FLASHW_CAPTION   = 1;
    public const uint FLASHW_TRAY      = 2;
    public const uint FLASHW_ALL       = 3;  // Caption + Tray
    public const uint FLASHW_TIMER     = 4;
    public const uint FLASHW_TIMERNOFG = 12; // Flash continuously until foreground
}
'@
        if (-not ([System.Management.Automation.PSTypeName]'FlashWindow').Type) {
            Add-Type -TypeDefinition $code -ErrorAction Stop
        }

        # Find terminal window handle
        $terminalNames = @("alacritty", "WindowsTerminal", "winterminal", "ConEmu", "ConEmu64")
        $hwnd = [IntPtr]::Zero
        foreach ($name in $terminalNames) {
            $proc = Get-Process -Name $name -ErrorAction SilentlyContinue | Select-Object -First 1
            if ($proc -and $proc.MainWindowHandle -ne [IntPtr]::Zero) {
                $hwnd = $proc.MainWindowHandle
                break
            }
        }

        if ($hwnd -eq [IntPtr]::Zero) {
            Write-Verbose "No terminal window found to flash"
            return $false
        }

        $flash = New-Object FlashWindow+FLASHWINFO
        $flash.cbSize   = [System.Runtime.InteropServices.Marshal]::SizeOf($flash)
        $flash.hwnd     = $hwnd
        $flash.dwFlags  = [FlashWindow]::FLASHW_TIMERNOFG  # Flash until focused
        $flash.uCount   = 0                                 # 0 = until foreground
        $flash.dwTimeout = 0

        return [FlashWindow]::FlashWindowEx([ref]$flash)
    }
    catch {
        Write-Verbose "Taskbar flash failed: $_"
        return $false
    }
}

# ── Helper: show Windows toast notification ──────────────────────────────────
function Show-TerminalToast {
    param([string]$Text)

    try {
        # Prefer BurntToast if available
        if (Get-Module -ListAvailable -Name BurntToast -ErrorAction SilentlyContinue) {
            Import-Module BurntToast -ErrorAction Stop
            $splat = @{
                Text            = "Claude Code", $Text
                AppLogo         = [System.Environment]::GetFolderPath('System') + '\shell32.dll'
                Silent          = $false
                ErrorAction     = 'Stop'
            }
            New-BurntToastNotification @splat
            return
        }
    }
    catch {
        Write-Verbose "BurntToast failed: $_"
    }

    # Fallback: use raw WinRT toast API
    try {
        [Windows.UI.Notifications.ToastNotificationManager, Windows.UI.Notifications, ContentType = WindowsRuntime] | Out-Null
        $template = [Windows.UI.Notifications.ToastNotificationManager]::GetTemplateContent(
            [Windows.UI.Notifications.ToastTemplateType]::ToastText02
        )
        $textNodes = $template.GetElementsByTagName("text")
        $textNodes.Item(0).AppendChild($template.CreateTextNode("Claude Code")) | Out-Null
        $textNodes.Item(1).AppendChild($template.CreateTextNode($Text)) | Out-Null
        $toast = [Windows.UI.Notifications.ToastNotification]::new($template)
        $appId = "Claude.Code.Terminal.Alert"
        [Windows.UI.Notifications.ToastNotificationManager]::CreateToastNotifier($appId).Show($toast)
        return
    }
    catch {
        Write-Verbose "WinRT toast fallback failed: $_"
    }

    # Last resort: play system sound only
    try {
        [System.Media.SystemSounds]::Asterisk.Play()
    }
    catch { }
}

# ── Main ─────────────────────────────────────────────────────────────────────
function Main {
    Write-Verbose "terminal-alert: starting (Message='$Message')"

    # Check if terminal is already focused — skip if user is looking at it
    $focused = Test-TerminalFocused
    Write-Verbose "terminal-alert: focused=$focused"
    if ($focused) {
        Write-Verbose "terminal-alert: terminal is focused, skipping notification"
        exit 0
    }

    # Flash taskbar (don't block on failure)
    Write-Verbose "terminal-alert: flashing taskbar..."
    $flashResult = Invoke-TaskbarFlash
    Write-Verbose "terminal-alert: flashResult=$flashResult"

    # Show toast notification
    Write-Verbose "terminal-alert: showing toast..."
    Show-TerminalToast -Text $Message
    Write-Verbose "terminal-alert: toast notification sent for message: $Message"

    # Play system notification sound
    try {
        [System.Media.SystemSounds]::Asterisk.Play()
        Write-Verbose "terminal-alert: notification sound played"
    }
    catch { }

    exit 0
}

# Entry point
try {
    Main
}
catch {
    # Never let a notification failure block Claude Code
    Write-Error "terminal-alert.ps1 failed: $_"
    exit 0
}
