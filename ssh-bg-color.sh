#!/usr/bin/env bash
# terminal_chopper — ssh background colour changer (bash, remote hosts)
#
# Source from ~/.bashrc:
#     [ -f "$HOME/.ssh/ssh-bg-color.sh" ] && . "$HOME/.ssh/ssh-bg-color.sh"
#
# Config: $HOME/.ssh/bg-colors.json  (override via $SSH_BG_CONFIG)
# Requires: jq
#
# Behaviour:
#   - Intercepts `ssh` in bash
#   - Uses `ssh -G` to resolve host aliases
#   - Looks up colour by resolved IPv4 first, then hostname
#   - Sets bg via OSC 11 AFTER successful connection (LocalCommand)
#   - On exit: resets to terminal default; PROMPT_COMMAND then repaints
#     this host's own colour (nested-ssh support)

: "${SSH_BG_CONFIG:=$HOME/.ssh/bg-colors.json}"

# Look up colour for an (ip, hostname) pair. Echoes the colour string or nothing.
_ssh_bg_lookup() {
    local ip="$1" host="$2"
    [ -f "$SSH_BG_CONFIG" ]  || return 0
    command -v jq >/dev/null || return 0
    jq -r --arg ip "$ip" --arg h "$host" '
        def glob2re: gsub("\\."; "\\.") | gsub("\\*"; ".*") | gsub("\\?"; ".");
        [.rules[] | select(
            ($ip != "" and ($ip | test("^" + (.match | glob2re) + "$"))) or
            ($h  != "" and ($h  | test("^" + (.match | glob2re) + "$")))
        )][0].color // empty
    ' "$SSH_BG_CONFIG" 2>/dev/null
}

# Best-effort local IPv4 (first non-loopback).
_ssh_bg_local_ip() {
    local ip
    ip=$(hostname -I 2>/dev/null | awk '{print $1}')
    if [ -z "$ip" ]; then
        ip=$(ip -4 addr show 2>/dev/null | awk '/inet / && !/127\./ {split($2,a,"/"); print a[1]; exit}')
    fi
    printf '%s' "$ip"
}

ssh() {
    if [ ! -f "$SSH_BG_CONFIG" ] || ! command -v jq >/dev/null; then
        command ssh "$@"; return
    fi

    local hostname ip color
    hostname=$(command ssh -G "$@" 2>/dev/null | awk '/^hostname / {print $2; exit}')
    if [ -z "$hostname" ]; then
        command ssh "$@"; return
    fi
    ip=$(getent hosts "$hostname" 2>/dev/null | awk '{print $1; exit}')

    color=$(_ssh_bg_lookup "$ip" "$hostname")
    if [ -z "$color" ]; then
        command ssh "$@"; return
    fi
    # Reject anything that isn't strict #RRGGBB - $color is interpolated into a
    # LocalCommand that runs locally, so a malformed config shouldn't reach ssh.
    if ! [[ "$color" =~ ^#[0-9a-fA-F]{6}$ ]]; then
        printf '[ssh-bg] ignoring invalid color %q for %s (expected #RRGGBB)\n' "$color" "$hostname" >&2
        command ssh "$@"; return
    fi

    local set_bg="printf '\\e]11;${color}\\a'"
    # Safety net: if ssh is killed unexpectedly, still reset bg
    trap 'printf "\e]111\a"' INT TERM
    command ssh -o PermitLocalCommand=yes -o "LocalCommand=$set_bg" "$@"
    local rc=$?
    # Reset to terminal default. PROMPT_COMMAND below will repaint this
    # host's own colour on the next prompt — before any character is shown.
    printf '\e]111\a'
    trap - INT TERM
    return $rc
}

# ---------------------------------------------------------------------------
# Nested-ssh support: every prompt reasserts THIS host's colour.
# When an inner ssh returns and our wrapper resets bg to default, the next
# prompt here paints it back to the host's colour before the cursor renders.
# Resolved once at source-time — re-source after editing bg-colors.json.
# ---------------------------------------------------------------------------
_ssh_bg_self_color=$(_ssh_bg_lookup "$(_ssh_bg_local_ip)" "$(hostname)")
if [ -n "$_ssh_bg_self_color" ]; then
    _ssh_bg_prompt() { printf '\e]11;%s\a' "$_ssh_bg_self_color"; }
    case "${PROMPT_COMMAND:-}" in
        *_ssh_bg_prompt*) : ;;
        *) PROMPT_COMMAND="_ssh_bg_prompt${PROMPT_COMMAND:+; $PROMPT_COMMAND}" ;;
    esac
fi
