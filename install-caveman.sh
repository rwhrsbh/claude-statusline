#!/usr/bin/env bash
# Installs the caveman plugin for Claude Code (recommended with this statusline), or
# updates it if it is already there. No clone needed:
#
#   curl -fsSL https://raw.githubusercontent.com/rwhrsbh/claude-statusline/main/install-caveman.sh | bash
#
# Another default mode (caveman | ultracave | megacave | manual | off; default ultracave):
#   curl -fsSL https://raw.githubusercontent.com/rwhrsbh/claude-statusline/main/install-caveman.sh | bash -s -- --mode megacave
# (or CAVEMAN_DEFAULT_MODE=megacave in the environment)
#
# What it does:
#   - installs caveman@caveman from github.com/JuliusBrussee/caveman with the `claude` CLI,
#     or, when it is installed, refreshes the marketplace and updates it to the latest version
#   - turns on auto-update for that marketplace (extraKnownMarketplaces.caveman.autoUpdate)
#   - sets env.CAVEMAN_DEFAULT_MODE in settings.json. An existing value is kept unless
#     --mode (or CAVEMAN_DEFAULT_MODE) asks for another one.
# Needs jq or node to edit settings.json; a copy is saved first as settings.json.bak-caveman.
# On Windows (Git Bash) it hands over to install-caveman.ps1.

# Everything is in main(), called on the last line, so a download that is cut off
# half way runs nothing.
main() {
  local base=https://raw.githubusercontent.com/rwhrsbh/claude-statusline/main
  local repo=JuliusBrussee/caveman plugin=caveman@caveman
  local mode=ultracave explicit=0
  if [ -n "${CAVEMAN_DEFAULT_MODE:-}" ]; then mode=$CAVEMAN_DEFAULT_MODE; explicit=1; fi
  while [ $# -gt 0 ]; do
    case $1 in
      --mode) mode=${2:-}; explicit=1; shift ;;
      --mode=*) mode=${1#--mode=}; explicit=1 ;;
      *) echo "Unknown option: $1 (supported: --mode MODE)" >&2; exit 1 ;;
    esac
    shift
  done
  mode=$(printf '%s' "$mode" | tr 'A-Z' 'a-z')
  case $mode in
    caveman|ultracave|megacave|manual|off) ;;
    *) echo "caveman install failed: mode '$mode' is not one of: caveman, ultracave, megacave, manual, off. Nothing was changed." >&2; exit 1 ;;
  esac

  local self_dir=""
  if [ -n "${BASH_SOURCE[0]:-}" ] && [ -f "${BASH_SOURCE[0]}" ]; then
    self_dir=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
  fi
  case "$(uname -s 2>/dev/null)" in
    MINGW*|MSYS*|CYGWIN*)
      local ps=powershell
      command -v pwsh >/dev/null 2>&1 && ps=pwsh
      [ "$explicit" = 1 ] && export CAVEMAN_DEFAULT_MODE=$mode || unset CAVEMAN_DEFAULT_MODE
      if [ -n "$self_dir" ] && [ -f "$self_dir/install-caveman.ps1" ]; then
        exec "$ps" -NoProfile -ExecutionPolicy Bypass -File "$self_dir/install-caveman.ps1"
      fi
      exec "$ps" -NoProfile -ExecutionPolicy Bypass -Command "irm $base/install-caveman.ps1 | iex" ;;
  esac

  local cfg=${CLAUDE_CONFIG_DIR:-$HOME/.claude}
  local settings=$cfg/settings.json
  die() { echo "caveman install failed: $*" >&2; exit 1; }

  command -v claude >/dev/null 2>&1 || die "the 'claude' command was not found. Install Claude Code first (https://code.claude.com). Nothing was changed."
  command -v jq >/dev/null 2>&1 || command -v node >/dev/null 2>&1 ||
    die "need jq or node to edit $settings. Install one and run this again. Nothing was changed."

  # ---- the plugin
  if claude plugin list --json 2>/dev/null | grep -q '"id": *"caveman@caveman"'; then
    echo "caveman is installed; updating it to the latest version..."
    claude plugin marketplace update caveman >/dev/null || die "could not refresh the caveman marketplace"
    claude plugin update "$plugin" || die "could not update $plugin"
  else
    echo "Installing caveman from github.com/$repo ..."
    claude plugin install caveman --marketplace "$repo" || die "could not install $plugin"
  fi

  # ---- settings.json: auto-update for the marketplace, default mode
  mkdir -p "$cfg" || die "cannot create $cfg"
  [ -s "$settings" ] || echo '{}' > "$settings"
  # prints one line per change made; leaves the file alone when nothing changes
  local report
  if command -v jq >/dev/null 2>&1; then
    jq -e 'type == "object"' "$settings" >/dev/null 2>&1 || die "$settings is not valid JSON. The plugin is installed, but settings were not changed."
    report=$(jq -r --arg m "$mode" --arg r "$repo" --argjson x "$explicit" '
      (if .extraKnownMarketplaces.caveman.autoUpdate == true then "Auto-update for the caveman marketplace is already on."
       else "Auto-update turned on for the caveman marketplace." end),
      (.env.CAVEMAN_DEFAULT_MODE as $c |
       if $c == null then "Default mode set: CAVEMAN_DEFAULT_MODE=\($m)"
       elif $c == $m then "Default mode is already \($m)."
       elif $x == 1 then "Default mode changed: \($c) -> \($m)"
       else "Default mode left as \($c) (to change it: add --mode \($m) to the install line)." end)' "$settings")
    cp -p "$settings" "$settings.bak-caveman"
    jq --arg m "$mode" --arg r "$repo" --argjson x "$explicit" '
      (if (.extraKnownMarketplaces.caveman | type) == "object"
       then .extraKnownMarketplaces.caveman.autoUpdate = true
       else .extraKnownMarketplaces.caveman = {source: {source: "github", repo: $r}, autoUpdate: true} end)
      | (if .env.CAVEMAN_DEFAULT_MODE == null or $x == 1 then .env.CAVEMAN_DEFAULT_MODE = $m else . end)' \
      "$settings" > "$settings.tmp-caveman" && cat "$settings.tmp-caveman" > "$settings" && rm -f "$settings.tmp-caveman" ||
      die "could not update $settings"
  else
    report=$(node -e '
      const fs = require("fs"), [f, m, r, x] = process.argv.slice(1);
      let j; try { j = JSON.parse(fs.readFileSync(f, "utf8")) } catch { process.exit(3) }
      if (j === null || typeof j !== "object" || Array.isArray(j)) process.exit(3);
      const out = [];
      const mk = j.extraKnownMarketplaces = j.extraKnownMarketplaces || {};
      if (mk.caveman && mk.caveman.autoUpdate === true) out.push("Auto-update for the caveman marketplace is already on.");
      else {
        if (mk.caveman && typeof mk.caveman === "object") mk.caveman.autoUpdate = true;
        else mk.caveman = { source: { source: "github", repo: r }, autoUpdate: true };
        out.push("Auto-update turned on for the caveman marketplace.");
      }
      const env = j.env = j.env || {}, c = env.CAVEMAN_DEFAULT_MODE;
      if (c == null) { env.CAVEMAN_DEFAULT_MODE = m; out.push("Default mode set: CAVEMAN_DEFAULT_MODE=" + m); }
      else if (c === m) out.push("Default mode is already " + m + ".");
      else if (x === "1") { env.CAVEMAN_DEFAULT_MODE = m; out.push("Default mode changed: " + c + " -> " + m); }
      else out.push("Default mode left as " + c + " (to change it: add --mode " + m + " to the install line).");
      fs.copyFileSync(f, f + ".bak-caveman");
      fs.writeFileSync(f, JSON.stringify(j, null, 2) + "\n");
      console.log(out.join("\n"));' "$settings" "$mode" "$repo" "$explicit") ||
      die "$settings is not valid JSON or could not be written. The plugin is installed, but settings were not changed."
  fi
  printf '%s\n' "$report"
  echo "Restart Claude Code to apply."
}

main "$@"
