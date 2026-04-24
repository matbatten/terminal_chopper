# terminal_chopper - local installer (Windows / PowerShell)
#
# Run once from this folder:
#     .\install-local.ps1
#
# What it does:
#   1. Seeds <this-folder>\bg-colors.json from bg-colors.example.json
#      (only if not already present - your real config is never overwritten)
#   2. Adds a dot-source line for ssh-bg-color.ps1 to your $PROFILE
#      (idempotent - safe to re-run)
#
# Notes:
#   - Runtime config lives in this folder (bg-colors.json), gitignored.
#   - Edit that file directly; no reload needed (function re-reads each call).

$ErrorActionPreference = 'Stop'
$scriptRoot = $PSScriptRoot

# 1. Seed config from example (don't overwrite existing)
$configSrc = Join-Path $scriptRoot 'bg-colors.example.json'
$configDst = Join-Path $scriptRoot 'bg-colors.json'
if (-not (Test-Path $configDst)) {
    Copy-Item $configSrc $configDst
    Write-Host "Installed config from example: $configDst"
} else {
    Write-Host "Config already present: $configDst (left untouched)"
}

# 2. Wire up $PROFILE
if (-not (Test-Path $PROFILE)) {
    New-Item -ItemType File -Path $PROFILE -Force | Out-Null
    Write-Host "Created $PROFILE"
}

$psScript  = Join-Path $scriptRoot 'ssh-bg-color.ps1'
$sourceLine = ". `"$psScript`""
$profileContent = Get-Content $PROFILE -Raw -ErrorAction SilentlyContinue
if (-not $profileContent) { $profileContent = '' }

if ($profileContent -notmatch [regex]::Escape($sourceLine)) {
    Add-Content $PROFILE "`n# terminal_chopper - ssh background colours`n$sourceLine`n"
    Write-Host "Added source line to $PROFILE"
} else {
    Write-Host "$PROFILE already sources ssh-bg-color.ps1"
}

Write-Host ""
Write-Host "Done." -ForegroundColor Green
Write-Host "Open a fresh PowerShell tab, or reload with:  . `$PROFILE"
Write-Host "Edit colours in:  $configDst"
