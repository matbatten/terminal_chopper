# terminal_chopper - ssh background colour changer (PowerShell)
#
# Source this file from your $PROFILE:
#     . "C:\Users\{user}\terminal_chopper\ssh-bg-color.ps1"
#
# Config: <this-script-folder>\bg-colors.json  (override via $env:SSH_BG_CONFIG)
#
# Behaviour:
#   - Intercepts `ssh` in PowerShell
#   - Uses `ssh -G` to resolve host aliases from ~/.ssh/config
#   - Looks up colour by resolved IPv4 first, then hostname
#   - Sets terminal bg via OSC 11 AFTER successful connection (LocalCommand)
#   - Resets bg to terminal default (OSC 111) when ssh exits

# Capture the script's folder at dot-source time so the `ssh` function can
# find its sibling bg-colors.json later (when $PSScriptRoot would be $null).
$TerminalChopperDir = $PSScriptRoot

function ssh {
    [CmdletBinding()]
    param(
        [Parameter(ValueFromRemainingArguments=$true, Position=0)]
        [string[]]$SshArgs
    )

    $configPath = if ($env:SSH_BG_CONFIG) {
        $env:SSH_BG_CONFIG
    } else {
        Join-Path $TerminalChopperDir 'bg-colors.json'
    }

    if (-not (Test-Path $configPath)) { & ssh.exe @SshArgs; return }

    try {
        $config = Get-Content $configPath -Raw | ConvertFrom-Json
    } catch {
        Write-Host "[ssh-bg] config parse error: $_" -ForegroundColor Yellow
        & ssh.exe @SshArgs; return
    }

    # Resolve canonical hostname through ~/.ssh/config aliases
    $hostname = $null
    $gOutput = & ssh.exe -G @SshArgs 2>$null
    if ($LASTEXITCODE -eq 0) {
        $line = $gOutput | Where-Object { $_ -match '^hostname ' } | Select-Object -First 1
        if ($line) { $hostname = ($line -split ' ', 2)[1] }
    }
    if (-not $hostname) { & ssh.exe @SshArgs; return }

    # Resolve to IPv4
    $ip = $null
    try {
        $ip = [System.Net.Dns]::GetHostAddresses($hostname) |
              Where-Object { $_.AddressFamily -eq 'InterNetwork' } |
              Select-Object -First 1 -ExpandProperty IPAddressToString
    } catch {}

    # Match rules - IP first, then hostname. First hit wins.
    $color = $null; $label = $null
    foreach ($rule in $config.rules) {
        if (($ip -and $ip -like $rule.match) -or ($hostname -and $hostname -like $rule.match)) {
            $color = $rule.color; $label = $rule.label; break
        }
    }

    if (-not $color) { & ssh.exe @SshArgs; return }

    # Reject anything that isn't strict #RRGGBB - $color is interpolated into a
    # LocalCommand that runs locally, so a malformed config shouldn't reach ssh.
    if ($color -notmatch '^#[0-9a-fA-F]{6}$') {
        Write-Host "[ssh-bg] ignoring invalid color '$color' for $hostname (expected #RRGGBB)" -ForegroundColor Yellow
        & ssh.exe @SshArgs; return
    }

    # Build LocalCommand via base64 - dodges cmd.exe/ssh quoting issues
    $scriptText = "[Console]::Out.Write([char]27 + ']11;$color' + [char]7)"
    $encoded = [Convert]::ToBase64String([System.Text.Encoding]::Unicode.GetBytes($scriptText))
    $localCmd = "powershell -NoProfile -EncodedCommand $encoded"

    $ipLabel = if ($ip) { $ip } else { '(no IPv4)' }
    Write-Host "[ssh-bg] $hostname -> $ipLabel | $label $color" -ForegroundColor DarkGray

    try {
        & ssh.exe -o PermitLocalCommand=yes -o "LocalCommand=$localCmd" @SshArgs
    } finally {
        # OSC 111 - reset bg to terminal's configured default
        [Console]::Out.Write("$([char]27)]111$([char]7)")
    }
}
