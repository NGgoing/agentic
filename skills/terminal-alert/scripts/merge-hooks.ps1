<#
.SYNOPSIS
    Merges Claude Code terminal-alert hooks into settings.json.
    Preserves all existing settings — only adds the Notification
    and PermissionRequest hooks if they don't already exist.
#>
param(
    [string]$SettingsPath = "$env:USERPROFILE\.claude\settings.json",
    [string]$AlertScriptPath = "$env:USERPROFILE\.claude\scripts\terminal-alert.ps1"
)

$ErrorActionPreference = "Stop"
$escapedScriptPath = $AlertScriptPath -replace '\\', '\\'

# Define the hooks to add
$newHooks = @{
    "Notification" = @(
        @{
            hooks = @(
                @{
                    type    = "command"
                    command = "powershell.exe -ExecutionPolicy Bypass -NoProfile -File `"$escapedScriptPath`" -Message `"Claude Code needs your attention`""
                }
            )
        }
    )
    "PermissionRequest" = @(
        @{
            hooks = @(
                @{
                    type    = "command"
                    command = "powershell.exe -ExecutionPolicy Bypass -NoProfile -File `"$escapedScriptPath`" -Message `"Claude Code is requesting permission`""
                }
            )
        }
    )
}

# Load existing settings or create new
$settings = @{}
if (Test-Path $SettingsPath) {
    $settings = Get-Content $SettingsPath -Raw | ConvertFrom-Json -AsHashtable
}

# Ensure hooks section exists
if (-not $settings.ContainsKey('hooks')) {
    $settings['hooks'] = @{}
}

# Merge each hook event (don't overwrite if already present)
foreach ($key in $newHooks.Keys) {
    if (-not $settings['hooks'].ContainsKey($key)) {
        $settings['hooks'][$key] = $newHooks[$key]
    }
}

# Write back with proper indentation
$json = $settings | ConvertTo-Json -Depth 10
$json | Set-Content -Path $SettingsPath -Encoding UTF8

Write-Host "Hooks merged successfully into $SettingsPath"

# Verify
$verify = Get-Content $SettingsPath -Raw | ConvertFrom-Json
$hookKeys = ($verify.hooks.PSObject.Properties | Where-Object { $_.Value -ne $null }).Name
Write-Host "Active hook events: $($hookKeys -join ', ')"
