# claude-statusline

A Claude Code statusline that shows, in one line:

```
[CAVEMAN:ULTRACAVE] │ Opus 5.5 │ ctx █████████░ 88% │ ↯ 91% │ ◷ 30m │ 5h ██████░░░░ 63% ↻2h04m │ 7d ██░░░░░░░░ 18% ↻3d20h
```

| Segment | What it shows |
|---------|---------------|
| `[CAVEMAN:…]` | Mode of the [caveman](https://github.com/JuliusBrussee/caveman) plugin: `[CAVEMAN]`, `[CAVEMAN:ULTRACAVE]`, `[CAVEMAN:MEGACAVE]` (short: `[C]`, `[C:U]`, `[C:M]`). Only while caveman is installed and active. |
| `Opus 5.5` | Current model (short: `O5.5`). |
| `ctx 88%` | Context used, counted against the auto-compact window like `/context` (Claude Code 2.1.336+). |
| `↯ 91%` | Prompt cache hit ratio for the session: share of input tokens read from the cache. Green from 80%, yellow from 50%, red below. |
| `◷ 30m` | Minutes until the prompt cache goes cold, `cold` once it has. |
| `5h` / `7d` | Usage of the 5-hour and 7-day limits, with time until reset (`↻`). |

Colors of `ctx`, `5h` and `7d`: green below 50%, yellow from 50%, red from 80%.

Two equivalent implementations: `statusline.ps1` (Windows PowerShell 5.1+ / PowerShell 7) and `statusline.sh`
(bash with `jq` or `node`).

### Requirements

- `↯` and `◷` need Claude Code **2.1.251 or later**, which sends `prompt_cache` to status line scripts. They appear
  after the first reply of a session and are hidden when prompt caching is off.
- `5h` / `7d` are sent by Claude Code only to claude.ai Pro, Max and Ultra subscribers, after the first reply.
- Anything Claude Code does not send is simply left out of the line.

## Install

One line, pasted into a terminal. Nothing to clone. Restart Claude Code afterwards.

**Recommended: statusline + [caveman](#caveman)**

Windows (PowerShell):

```powershell
irm https://raw.githubusercontent.com/rwhrsbh/claude-statusline/main/install.ps1 | iex; irm https://raw.githubusercontent.com/rwhrsbh/claude-statusline/main/install-caveman.ps1 | iex
```

Linux / macOS:

```bash
curl -fsSL https://raw.githubusercontent.com/rwhrsbh/claude-statusline/main/install.sh | bash && curl -fsSL https://raw.githubusercontent.com/rwhrsbh/claude-statusline/main/install-caveman.sh | bash
```

**Statusline only**

```powershell
irm https://raw.githubusercontent.com/rwhrsbh/claude-statusline/main/install.ps1 | iex
```

```bash
curl -fsSL https://raw.githubusercontent.com/rwhrsbh/claude-statusline/main/install.sh | bash
```

**Without the caveman badge** (for example, caveman is installed but you do not want it in the line):

```powershell
$env:STATUSLINE_NO_CAVEMAN = 1; irm https://raw.githubusercontent.com/rwhrsbh/claude-statusline/main/install.ps1 | iex
```

```bash
curl -fsSL https://raw.githubusercontent.com/rwhrsbh/claude-statusline/main/install.sh | bash -s -- --no-caveman
```

This adds `-NoCaveman` / `--no-caveman` to the `command` in `settings.json`. On an existing install only that flag
is added; the rest of your `statusLine` entry stays as it is.

### What the installer does

- Downloads one file, `statusline.ps1` (Windows) or `statusline.sh` (Linux / macOS), into `~/.claude`
  (or `$CLAUDE_CONFIG_DIR`).
- Sets `statusLine` in `settings.json` to run it, with `refreshInterval: 30` so the cache timer keeps ticking
  while you are idle. Only that entry is changed; a `statusLine` that already runs this script is left as it is,
  so options you added by hand survive.
- Keeps whatever it replaces, so the uninstaller can put it back:
  - `settings.json.bak-statusline`: a full copy of `settings.json` from before the install
  - `statusline.prev.json`: the `statusLine` you had before
  - `statusline.ps1.bak-statusline` / `statusline.sh.bak-statusline`: a different script of the same name that was
    already there
- On Windows the PowerShell version is always installed, also when the `curl … | bash` line is run from Git Bash.
  It runs with `pwsh` when PowerShell 7 is installed (about twice as fast to start), otherwise with `powershell`.
- On Linux / macOS the script needs `jq` or `node`. If neither is installed, the installer offers to install `jq`
  with your package manager (`apt-get`, `dnf`, `yum`, `pacman`, `zypper`, `apk` or `brew`). If you decline,
  nothing is changed. With no terminal to ask on (CI, a Docker build) it installs `jq` without asking, and stops
  without changing anything if that needs a `sudo` password.

### Updates

The installed script updates itself at most once a day, in the background after the line is printed, so the
statusline is never slowed down. It replaces itself only with a file that:

- is this statusline (its header line matches),
- is valid (`bash -n` for `statusline.sh`, the PowerShell parser for `statusline.ps1`), and
- has a **higher** `statusline-version` than the installed one, so an update never goes backwards.

The time of the last check is kept in `.statusline-update` next to the script. A script inside a git checkout
never updates itself.

Auto-update runs code from this repository's `main` branch on your machine. To review each update yourself, turn
it off with `-NoUpdate` / `--no-update` in the `command`, or `CLAUDE_STATUSLINE_NO_UPDATE=1`, and update by
running the install line again.

Copies installed before auto-update existed (before December 2026) have to be updated once by hand: run the install
line again.

## Caveman

[Caveman](https://github.com/JuliusBrussee/caveman) is a Claude Code plugin that makes Claude answer tersely and
saves output tokens; the `[CAVEMAN:…]` badge shows its mode. The statusline installer does not install it.
`install-caveman` does:

```powershell
irm https://raw.githubusercontent.com/rwhrsbh/claude-statusline/main/install-caveman.ps1 | iex
```

```bash
curl -fsSL https://raw.githubusercontent.com/rwhrsbh/claude-statusline/main/install-caveman.sh | bash
```

- Installs `caveman@caveman` with the `claude` CLI, or updates it to the latest version if it is already installed.
- Turns on auto-update for the caveman marketplace, so Claude Code keeps the plugin current.
- Sets the default mode to `ultracave` (`env.CAVEMAN_DEFAULT_MODE` in `settings.json`). A mode you already set is
  kept. To choose another one (`caveman`, `ultracave`, `megacave`, `manual` or `off`):

  ```powershell
  $env:CAVEMAN_DEFAULT_MODE = 'megacave'; irm https://raw.githubusercontent.com/rwhrsbh/claude-statusline/main/install-caveman.ps1 | iex
  ```

  ```bash
  curl -fsSL https://raw.githubusercontent.com/rwhrsbh/claude-statusline/main/install-caveman.sh | bash -s -- --mode megacave
  ```

- Saves a copy of `settings.json` first, as `settings.json.bak-caveman`.
- Needs Claude Code's `claude` command, and on Linux / macOS `jq` or `node`.

Caveman changes how Claude answers in every session. Switch modes in a session with `/caveman`, `/ultracave`,
`/megacave`; turn it off with "stop caveman".

## Uninstall

**Statusline** (asks whether to remove caveman too, if it is installed):

```powershell
irm https://raw.githubusercontent.com/rwhrsbh/claude-statusline/main/uninstall.ps1 | iex
```

```bash
curl -fsSL https://raw.githubusercontent.com/rwhrsbh/claude-statusline/main/uninstall.sh | bash
```

To decide about caveman up front, instead of being asked:

| | PowerShell | bash |
|-|------------|------|
| remove caveman too | `$env:STATUSLINE_UNINSTALL_CAVEMAN = 1; irm … \| iex` | `curl … \| bash -s -- --with-caveman` |
| keep caveman | `$env:STATUSLINE_UNINSTALL_CAVEMAN = 0; irm … \| iex` | `curl … \| bash -s -- --keep-caveman` |

With no terminal to ask on, caveman is kept.

- If `statusLine` is this statusline, it is removed and the one you had before the install is restored.
- If `statusLine` is something else, the uninstaller tells you and asks before removing it. With no terminal to
  ask on, it leaves it alone.
- The script, `statusline.prev.json` and the update stamp `.statusline-update` are deleted; a script that the
  installer moved aside is put back. `settings.json.bak-statusline` is kept.

**Caveman only** (the statusline stays):

```powershell
irm https://raw.githubusercontent.com/rwhrsbh/claude-statusline/main/uninstall-caveman.ps1 | iex
```

```bash
curl -fsSL https://raw.githubusercontent.com/rwhrsbh/claude-statusline/main/uninstall-caveman.sh | bash
```

- Uninstalls the plugin and its marketplace with the `claude` CLI.
- Removes `CAVEMAN_DEFAULT_MODE` and the caveman marketplace entry from `settings.json` (copy in
  `settings.json.bak-caveman`).
- Deletes caveman's mode flag (`.caveman-active`) and session files, so the badge goes away.
- Keeps caveman's history (`.caveman-history.jsonl`, `.caveman-mode-log.jsonl`). To delete it too:
  `$env:CAVEMAN_PURGE = 1` before the PowerShell line, or `bash -s -- --purge` after the curl line.

## Fits the terminal width

The line is fitted to the terminal width (`$COLUMNS`, else the console width). When the full line does not fit,
it is shortened step by step, names first, then bars, and only then the reset times:

| Level | Change | Example |
|-------|--------|---------|
| 0 | full | `[CAVEMAN:ULTRACAVE] │ Opus 5.5 │ ctx █████████░ 88% │ ↯ 91% │ ◷ 30m │ 5h ██████░░░░ 63% ↻2h04m │ …` |
| 1 | caveman badge shortened | `[C:U] │ Opus 5.5 │ …` |
| 2 | model shortened | `[C:U] │ O5.5 │ …` |
| 3 | 5-cell bars | `… ctx ████░ 88% │ … │ 5h ███░░ 63% ↻2h04m │ …` |
| 4 | percent only | `[C:U] │ O5.5 │ ctx 88% │ ↯ 91% │ ◷ 30m │ 5h 63% ↻2h04m │ 7d 18% ↻3d20h` |
| 5 | reset times hidden | `[C:U] │ O5.5 │ ctx 88% │ ↯ 91% │ ◷ 30m │ 5h 63% │ 7d 18%` |
| 6 | model hidden | `[C:U] │ ctx 88% │ ↯ 91% │ ◷ 30m │ 5h 63% │ 7d 18%` |
| 7 | caveman badge hidden | `ctx 88% │ ↯ 91% │ ◷ 30m │ 5h 63% │ 7d 18%` |
| 8 | `7d` hidden | `ctx 88% │ ↯ 91% │ ◷ 30m │ 5h 63%` |

`ctx`, `↯`, `◷` and `5h` are never hidden.

## Options

The installer sets none. To use one, add it after the script path in the `command` in `settings.json`; updates
keep your edited `command`.

| PowerShell | bash | |
|------------|------|-|
| `-Width 80` / `-Width 60%` | `--width 80` / `--width 60%` | fit into N columns, or a percentage of the terminal width |
| `-Level N` | `--level N` | always use layout N (0–8) from the table above |
| `-Reserve N` | `--reserve N` | columns kept free at the right edge (default 4) |
| `-NoCaveman` | `--no-caveman` | never show the caveman badge |
| `-NoUpdate` | `--no-update` | no automatic update (also `CLAUDE_STATUSLINE_NO_UPDATE=1`) |

`-Ttl` / `--ttl` from older versions are still accepted and ignored. `CLAUDE_CONFIG_DIR` is respected.

## Manual setup

Put the script anywhere and add a `statusLine` to `settings.json`:

```json
"statusLine": {
  "type": "command",
  "command": "pwsh -NoProfile -NonInteractive -ExecutionPolicy Bypass -File \"C:\\path\\to\\statusline.ps1\"",
  "refreshInterval": 30
}
```

```json
"statusLine": {
  "type": "command",
  "command": "bash \"/path/to/statusline.sh\"",
  "refreshInterval": 30
}
```

Keep `refreshInterval` well above the time one run takes. Every refresh starts a new shell: about 0.7 s with
PowerShell 7 (`pwsh`), about 1.5 s with Windows PowerShell 5.1 (`powershell`). A 5 s interval keeps a PowerShell
process running most of the time in every open session, which is enough to make Claude Code stutter on a busy
machine. The timer shows whole minutes, so 30 s loses nothing.

## Notes

- The cache timer is `prompt_cache.expires_at − now`. Claude Code computes `expires_at` from the API's cache token
  counts for the main conversation (subagents are not counted) and redraws the line when it passes. The script
  makes no network requests for it.
- The line is redrawn only when Claude Code runs the script: on events and every `refreshInterval`. After sleep or
  a long idle the old text can stay on screen until the next run.
- Neither script can block Claude Code: stdin is skipped when it is a terminal and abandoned if it is never closed,
  and `statusline.ps1` kills itself after 4 s if anything stalls. It also leaves the console code page untouched.
- `statusline.ps1` is kept pure ASCII (glyphs are written as code points), so it works with or without a BOM.

## Development

```bash
git clone https://github.com/rwhrsbh/claude-statusline
```

- `.\install.ps1` or `./install.sh` run from the clone installs the copy in that folder instead of downloading it,
  which is the way to try local changes. The same goes for the other install and uninstall scripts.
- A statusline run from a git checkout never updates itself.
- Every change to `statusline.ps1` or `statusline.sh` must raise its `# statusline-version:` line (`YYYYMMDDNN`),
  or installed copies will not pick it up.
