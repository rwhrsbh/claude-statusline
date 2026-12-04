# claude-statusline

A Claude Code statusline that shows, in one line:

```
[CAVEMAN:ULTRA] │ Sonnet 5.5 │ ctx ████░░░░░░ 42% │ ◷ 60m │ 5h ██████░░░░ 63% ↻2h04m │ 7d ██░░░░░░░░ 18% ↻3d20h
```

- `ctx` – context window usage
- `◷ 60m` – minutes left in the prompt cache (counts down while idle, `cold` when expired), from the
  `prompt_cache` data Claude Code sends (v2.1.251 or later; not shown on older versions or before the first reply).
- `5h` / `7d` – subscription rate limits with time until reset (only shown if Claude Code provides them)
- `[CAVEMAN:…]` – only if the [caveman](https://github.com/JuliusBrussee/caveman) plugin is installed and active; silently skipped otherwise

Two equivalent implementations: `statusline.ps1` (Windows PowerShell 5.1+/7) and `statusline.sh` (bash + `jq` or `node`).

## Install

One line, pasted into a terminal. Nothing to clone.

Windows (PowerShell):

```powershell
irm https://raw.githubusercontent.com/rwhrsbh/claude-statusline/main/install.ps1 | iex
```

Linux / macOS:

```bash
curl -fsSL https://raw.githubusercontent.com/rwhrsbh/claude-statusline/main/install.sh | bash
```

Then restart Claude Code. The script updates itself (see [Auto-update](#auto-update)); to update by
hand, run the same line again: it replaces the script and leaves your `statusLine` entry as it is.

What the installer does:

- Downloads one file, `statusline.ps1` (Windows) or `statusline.sh` (Linux / macOS), into `~/.claude`
  (or `$CLAUDE_CONFIG_DIR`).
- Sets `statusLine` in `settings.json` to run it, with `refreshInterval: 30` so the cache timer keeps
  ticking while you are idle. Only that entry is changed.
- Keeps whatever it replaces, so the uninstaller can put it back:
  - `settings.json.bak-statusline`: a full copy of `settings.json` from before the install
  - `statusline.prev.json`: the `statusLine` you had before
  - `statusline.ps1.bak-statusline` / `statusline.sh.bak-statusline`: a different script of the same
    name that was already there
- On Windows the PowerShell version is always installed, even if you run the `curl … | bash` line from Git Bash.
- On Linux / macOS the script needs `jq` or `node`. If neither is installed, the installer says so and
  offers to install `jq` with your package manager (`apt-get`, `dnf`, `yum`, `pacman`, `zypper`, `apk`
  or `brew`). If you decline, nothing is changed. When there is no terminal to ask on (CI, a Docker build),
  it installs `jq` without asking, and stops without changing anything if that needs a `sudo` password.

## Uninstall

Windows (PowerShell):

```powershell
irm https://raw.githubusercontent.com/rwhrsbh/claude-statusline/main/uninstall.ps1 | iex
```

Linux / macOS:

```bash
curl -fsSL https://raw.githubusercontent.com/rwhrsbh/claude-statusline/main/uninstall.sh | bash
```

- If `statusLine` is this statusline, it is removed and the one you had before the install is restored.
- If `statusLine` is something else, the uninstaller tells you and asks before removing it. With no
  terminal to ask on, it leaves it alone.
- The statusline script, `statusline.prev.json` and the auto-update stamp `.statusline-update` are deleted; a script that the installer moved aside is
  put back. `settings.json.bak-statusline` is kept.

## Auto-update

At most once a day the installed script checks GitHub for a newer version, in the background after the
line is printed, so the statusline is never slowed down. The file is replaced only when:

- the downloaded file is this statusline (its header line matches),
- it is valid (`bash -n` for `statusline.sh`, the PowerShell parser for `statusline.ps1`), and
- its `statusline-version` is **higher** than the installed one, so an update never goes backwards.

The last check time is the file `.statusline-update` next to the script. A script inside a git
checkout never updates itself, so a clone you are editing is left alone.

Turn it off with `-NoUpdate` / `--no-update` in the `command`, or with `CLAUDE_STATUSLINE_NO_UPDATE=1`.
Auto-update runs code from this repository's `main` branch on your machine every day; turn it off if you
would rather review each update first.

Every change to a script must raise its `# statusline-version:` line (`YYYYMMDDNN`), or installed
copies will not pick it up.

Copies installed before auto-update existed have to be updated once by hand (run the install line again).

## From a clone

```bash
git clone https://github.com/rwhrsbh/claude-statusline
```

Running `.\install.ps1` or `./install.sh` from the clone installs the copy in that folder instead of
downloading it, which is the way to try local changes.

## Manual setup

Put `statusline.ps1` or `statusline.sh` anywhere and add this to `settings.json`:

```json
"statusLine": {
  "type": "command",
  "command": "pwsh -NoProfile -NonInteractive -ExecutionPolicy Bypass -File \"C:\\path\\to\\statusline.ps1\"",
  "refreshInterval": 30
}
```

Keep `refreshInterval` well above the time one run takes. Every refresh starts a new shell:
about 0.7 s with PowerShell 7 (`pwsh`), about 1.5 s with Windows PowerShell 5.1 (`powershell`).
A 5 s interval keeps a PowerShell process running most of the time in every open session, which
is enough to make Claude Code stutter or freeze on a busy machine. The timer shows whole minutes,
so 30 s loses nothing. The installer picks `pwsh` when it is installed.

## Adapts to width

The line is fitted to the terminal width (`$COLUMNS`). When it does not fit, the layout degrades step by step:

| Level | Change |
|-------|--------|
| 0 | full: 10-cell bars + reset times |
| 1 | drop reset times |
| 2 | 5-cell bars |
| 3 | percent only (no bars) |
| 4 | model shortened: `Sonnet 5.5` → `S5.5` |
| 5 | caveman badge shortened: `[C:U]` |
| 6 | drop model |
| 7 | drop caveman badge |
| 8 | drop `7d` |

## Options

The installer sets none: the line already fits itself to the terminal width. To use one, add it after the
script path in the `command` in `settings.json`. Updating keeps your edited `command`.

| PowerShell | bash | |
|------------|------|-|
| `-Width 80` / `-Width 60%` | `--width 80` / `--width 60%` | fit into N columns, or a percentage of the terminal width |
| `-Level N` | `--level N` | force a layout (0–8), no auto-fit |
| `-Reserve N` | `--reserve N` | columns kept free at the right edge (default 4) |
| `-NoCaveman` | `--no-caveman` | never show the caveman badge |
| `-NoUpdate` | `--no-update` | no automatic update (also `CLAUDE_STATUSLINE_NO_UPDATE=1`) |

`CLAUDE_CONFIG_DIR` is respected.

## Notes

- The cache countdown is `prompt_cache.expires_at − now`. Claude Code computes `expires_at` for the main
  conversation (subagents not counted) and also redraws the line when it passes. No timer when caching is off
  (`caching_observed: false`).
- The line is only redrawn when Claude Code runs the script (every `refreshInterval` and on events).
  After sleep or a long idle the old text can stay on screen until the next run.
- `statusline.ps1` is kept pure ASCII (glyphs are written as code points), so it works with or without a BOM.
- Neither script can block Claude Code: stdin is skipped when it is a terminal and abandoned if it is
  never closed, and `statusline.ps1` kills itself after 4 s if anything stalls. It also leaves the
  console code page untouched.
