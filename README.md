# terminal_chopper

Changes your Windows Terminal background colour when you SSH into a known host, and changes it back on exit. Each terminal tab/window is independent — a green tab for one host and a red tab for another at the same time works fine.

Works on PowerShell (laptop) and bash (remote Linux hosts). Nested SSH is handled: hop laptop → A → B and each hop shows the right colour, with A's colour reasserted when you exit B.

## How it works

1. You run `ssh somehost` in PowerShell or bash.
2. The wrapper function resolves `somehost` through `~/.ssh/config` aliases (`ssh -G`) and looks up its IPv4.
3. If the IP or hostname matches a rule in `bg-colors.json`, the wrapper hands ssh an `-o LocalCommand=...` flag.
4. OpenSSH runs `LocalCommand` **after** the connection succeeds — that's when the OSC 11 escape fires and the background changes.
5. On exit (or signal), the wrapper emits OSC 111, resetting the background to your terminal's configured default.
6. On remote bash hosts, `PROMPT_COMMAND` repaints the host's own colour on every prompt — this is how nested SSH exits cleanly.

## Install

### Local (Windows, PowerShell)

```powershell
cd C:\Users\{user}\terminal_chopper
.\install-local.ps1
. $PROFILE
```

The installer:
- Seeds `terminal_chopper\bg-colors.json` from `bg-colors.example.json` (only if missing — your real config is never overwritten)
- Adds a dot-source line to `$PROFILE` pointing at `ssh-bg-color.ps1`

Runtime config lives **in this folder** — `bg-colors.json` sits next to the script. It's gitignored, so cloning the repo on a new machine leaves it absent until the installer seeds it.

### Remote (Linux hosts)

Needs `jq` on the remote (`sudo apt install jq` or equivalent — installer warns if missing).

From your laptop:

```powershell
scp -r C:\Users\{user}\terminal_chopper user@host:~/
ssh user@host 'bash ~/terminal_chopper/install-remote.sh && source ~/.bashrc'
```

Or if you have Claude Code running on the remote, just say "run `bash ~/terminal_chopper/install-remote.sh`".

## Adding a host

Edit `terminal_chopper\bg-colors.json` (Windows) or `~/.ssh/bg-colors.json` (Linux). Add an entry to `rules`:

```json
{ "match": "192.168.50.99", "color": "#360e01", "label": "GAIA-AI_Red" }
```

- `match` — IPv4 or hostname, supports shell-glob wildcards `*` and `?` (NOT regex)
- `color` — 6-digit hex `#RRGGBB`
- `label` — shown in the `[ssh-bg]` log line when you connect

Rules match against the resolved IPv4 first, then the hostname. **First match wins** — put specific rules before wildcards.

No reload needed on the laptop — the PowerShell function reads the file each time. On remote hosts, re-source `~/.bashrc` after editing (the self-colour for nested-SSH is cached at source time).

## Colour cheat sheet

Keep values very dark (`#050505` – `#181818` range) so foreground text stays readable. One channel slightly elevated gives the tint.

| Feel | Hex |
|---|---|
| Near-black red (prod / danger) | `#120000` |
| Near-black yellow (staging / caution) | `#121200` |
| Near-black green (dev / safe) | `#001200` |
| Near-black blue (internal / generic) | `#000a14` |
| Near-black purple (special) | `#0a0012` |
| Near-black cyan (ops / monitoring) | `#001214` |

Bump any channel to `#18`–`#1c` for more visible tint. Past `~#20` your text contrast starts to suffer.

## Nested SSH behaviour

- Laptop → A: laptop sets bg to A's colour
- A → B: A's wrapper sets bg to B's colour
- Exit B: bg resets to default, then A's `PROMPT_COMMAND` repaints A's colour before the next character is shown (no visible flash — both escapes are written before the terminal renders)
- Exit A: laptop's `finally` resets to terminal default

## Files

| File | Purpose |
|---|---|
| `bg-colors.example.json` | Template — committed, used by installers to seed fresh machines |
| `bg-colors.json` | Your real config — gitignored |
| `ssh-bg-color.ps1` | PowerShell `ssh` wrapper (laptop) |
| `ssh-bg-color.sh` | Bash `ssh` wrapper (remote Linux) — includes `PROMPT_COMMAND` nested-SSH logic |
| `install-local.ps1` | Installer for the laptop |
| `install-remote.sh` | Installer for a Linux host |
| `.gitignore` | Excludes `bg-colors.json` |

## Troubleshooting

**Colour doesn't change at all.** Check the `[ssh-bg]` log line when you connect — if it's missing, no rule matched. If it's present but no colour appears, your terminal isn't honouring OSC 11. Windows Terminal supports it; mintty (Git Bash) supports it; older ConEmu builds don't.

**Colour is wrong on a known host.** Run `ssh -G hostname | grep '^hostname '` to see what alias resolution gives you, and confirm that matches your rule.

**Colour stays set after exit.** The wrapper's `finally` block should have reset it. Manually reset with (PowerShell):
```powershell
[Console]::Out.Write("$([char]27)]111$([char]7)")
```
Or bash:
```bash
printf '\e]111\a'
```

**`install-remote.sh` says jq is missing.** The wrapper falls back to plain `ssh` without colour change until `jq` is installed.

**Nested SSH exits go to default instead of the host's colour.** Means the remote's `PROMPT_COMMAND` hook didn't attach — re-source `~/.bashrc`, or check that the host itself has a matching rule in its local `bg-colors.json`.
