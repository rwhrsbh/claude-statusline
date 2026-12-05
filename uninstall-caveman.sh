#!/usr/bin/env bash
# Removes the caveman plugin that install-caveman.sh set up. No clone needed:
#
#   curl -fsSL https://raw.githubusercontent.com/rwhrsbh/claude-statusline/main/uninstall-caveman.sh | bash
#
# - uninstalls caveman@caveman and removes the caveman marketplace with the `claude` CLI
# - removes env.CAVEMAN_DEFAULT_MODE and extraKnownMarketplaces.caveman from settings.json
#   (a copy is saved first as settings.json.bak-caveman; needs jq or node)
# - deletes caveman's mode flag (.caveman-active*) and .caveman-sessions, so the statusline
#   badge goes away. Its history (.caveman-history.jsonl, .caveman-mode-log.jsonl) is kept;
#   --purge (or CAVEMAN_PURGE=1) deletes it too:
#     curl -fsSL https://raw.githubusercontent.com/rwhrsbh/claude-statusline/main/uninstall-caveman.sh | bash -s -- --purge
# The statusline itself is not touched (uninstall.sh removes it).
# On Windows (Git Bash) it hands over to uninstall-caveman.ps1.

# Everything is in main(), called on the last line, so a download that is cut off
# half way runs nothing.
main() {
  local base=https://raw.githubusercontent.com/rwhrsbh/claude-statusline/main
  local plugin=caveman@caveman purge=0 a
  case ${CAVEMAN_PURGE:-} in 1|true|yes) purge=1 ;; esac
  for a in "$@"; do
    case $a in
      --purge) purge=1 ;;
      *) echo "Unknown option: $a (supported: --purge)" >&2; exit 1 ;;
    esac
  done

  local self_dir=""
  if [ -n "${BASH_SOURCE[0]:-}" ] && [ -f "${BASH_SOURCE[0]}" ]; then
    self_dir=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
  fi
  case "$(uname -s 2>/dev/null)" in
    MINGW*|MSYS*|CYGWIN*)
      local ps=powershell
      command -v pwsh >/dev/null 2>&1 && ps=pwsh
      [ "$purge" = 1 ] && export CAVEMAN_PURGE=1
      if [ -n "$self_dir" ] && [ -f "$self_dir/uninstall-caveman.ps1" ]; then
        exec "$ps" -NoProfile -ExecutionPolicy Bypass -File "$self_dir/uninstall-caveman.ps1"
      fi
      exec "$ps" -NoProfile -ExecutionPolicy Bypass -Command "irm $base/uninstall-caveman.ps1 | iex" ;;
  esac

  local cfg=${CLAUDE_CONFIG_DIR:-$HOME/.claude}
  local settings=$cfg/settings.json
  die() { echo "caveman uninstall failed: $*" >&2; exit 1; }

  # ---- the plugin and its marketplace
  if command -v claude >/dev/null 2>&1; then
    if claude plugin list --json 2>/dev/null | grep -q '"id": *"caveman@caveman"'; then
      claude plugin uninstall "$plugin" || die "could not uninstall $plugin"
    else
      echo "The caveman plugin is not installed."
    fi
    if claude plugin marketplace list --json 2>/dev/null | grep -q '"name": *"caveman"'; then
      claude plugin marketplace remove caveman || die "could not remove the caveman marketplace"
    fi
  else
    echo "The 'claude' command was not found, so the plugin itself was not uninstalled; cleaning up settings and files only."
  fi

  # ---- settings.json
  if [ -s "$settings" ]; then
    local filter='
      (if (.env | type) == "object" then .env |= del(.CAVEMAN_DEFAULT_MODE) | (if .env == {} then del(.env) else . end) else . end)
      | (if (.extraKnownMarketplaces | type) == "object" then .extraKnownMarketplaces |= del(.caveman)
           | (if .extraKnownMarketplaces == {} then del(.extraKnownMarketplaces) else . end) else . end)'
    local changed=0
    if command -v jq >/dev/null 2>&1; then
      jq -e 'type == "object"' "$settings" >/dev/null 2>&1 || die "$settings is not valid JSON; it was left as it is."
      if [ "$(jq -c . "$settings")" != "$(jq -c "$filter" "$settings")" ]; then
        cp -p "$settings" "$settings.bak-caveman"
        jq "$filter" "$settings" > "$settings.tmp-caveman" && cat "$settings.tmp-caveman" > "$settings" && rm -f "$settings.tmp-caveman" ||
          die "could not update $settings"
        changed=1
      fi
    elif command -v node >/dev/null 2>&1; then
      changed=$(node -e '
        const fs = require("fs"), f = process.argv[1];
        let j; try { j = JSON.parse(fs.readFileSync(f, "utf8")) } catch { process.exit(3) }
        if (j === null || typeof j !== "object" || Array.isArray(j)) process.exit(3);
        const before = JSON.stringify(j);
        for (const [p, c] of [["env", "CAVEMAN_DEFAULT_MODE"], ["extraKnownMarketplaces", "caveman"]]) {
          const o = j[p];
          if (o && typeof o === "object" && !Array.isArray(o)) { delete o[c]; if (!Object.keys(o).length) delete j[p]; }
        }
        if (JSON.stringify(j) === before) { console.log(0); process.exit(0); }
        fs.copyFileSync(f, f + ".bak-caveman");
        fs.writeFileSync(f, JSON.stringify(j, null, 2) + "\n");
        console.log(1);' "$settings") || die "$settings is not valid JSON or could not be written; it was left as it is."
    else
      echo "Neither jq nor node found: remove \"CAVEMAN_DEFAULT_MODE\" from \"env\" in $settings by hand."
    fi
    [ "$changed" = 1 ] && echo "Removed CAVEMAN_DEFAULT_MODE and the caveman marketplace entry from $settings"
  fi

  # ---- caveman's own files in the config folder
  local f
  for f in "$cfg"/.caveman-active* "$cfg/.caveman-sessions"; do
    [ -e "$f" ] || [ -L "$f" ] || continue
    rm -rf "$f" && echo "Deleted $f"
  done
  if [ "$purge" = 1 ]; then
    for f in "$cfg/.caveman-history.jsonl" "$cfg/.caveman-mode-log.jsonl"; do
      [ -e "$f" ] && rm -f "$f" && echo "Deleted $f"
    done
  elif [ -e "$cfg/.caveman-history.jsonl" ]; then
    echo "Kept caveman history (.caveman-history.jsonl, .caveman-mode-log.jsonl); --purge deletes it."
  fi
  echo "Restart Claude Code to apply."
}

main "$@"
