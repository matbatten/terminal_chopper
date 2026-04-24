#!/usr/bin/env bash
# terminal_chopper — remote installer (bash, Linux hosts)
#
# Usage:
#   Either copy this whole folder to the remote host and run:
#       ./install-remote.sh
#   Or, from your laptop:
#       scp -r terminal_chopper user@host:~/ && ssh user@host 'bash ~/terminal_chopper/install-remote.sh'
#
# What it does:
#   1. Ensures ~/.ssh exists
#   2. Seeds ~/.ssh/bg-colors.json from bg-colors.example.json
#      (only if not already present — your real config is never overwritten)
#   3. Copies ssh-bg-color.sh to ~/.ssh/ (always — so updates land)
#   4. Adds a source line to ~/.bashrc (idempotent)
#   5. Warns if jq is not installed

set -euo pipefail
script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

mkdir -p "$HOME/.ssh"

# 1. Seed config from example (don't overwrite)
if [ ! -f "$HOME/.ssh/bg-colors.json" ]; then
    cp "$script_dir/bg-colors.example.json" "$HOME/.ssh/bg-colors.json"
    echo "Installed config from example: ~/.ssh/bg-colors.json"
else
    echo "Config already present: ~/.ssh/bg-colors.json (left untouched)"
fi

# 2. Install/update the function script
cp "$script_dir/ssh-bg-color.sh" "$HOME/.ssh/ssh-bg-color.sh"
echo "Installed: ~/.ssh/ssh-bg-color.sh"

# 3. Wire up ~/.bashrc
src_line='[ -f "$HOME/.ssh/ssh-bg-color.sh" ] && . "$HOME/.ssh/ssh-bg-color.sh"'
touch "$HOME/.bashrc"
if ! grep -qF "$src_line" "$HOME/.bashrc"; then
    {
        echo ""
        echo "# terminal_chopper — ssh background colours"
        echo "$src_line"
    } >> "$HOME/.bashrc"
    echo "Added source line to ~/.bashrc"
else
    echo "~/.bashrc already sources ssh-bg-color.sh"
fi

# 4. jq check
echo ""
if ! command -v jq >/dev/null; then
    echo "WARNING: jq is not installed — ssh-bg-color will fall back to plain ssh."
    echo "  Debian/Ubuntu:  sudo apt install jq"
    echo "  RHEL/Fedora:    sudo dnf install jq"
    echo "  Alpine:         apk add jq"
else
    echo "jq present: $(jq --version)"
fi

echo ""
echo "Done."
echo "Reload now with:  source ~/.bashrc"
echo "Edit colours in:  ~/.ssh/bg-colors.json"
