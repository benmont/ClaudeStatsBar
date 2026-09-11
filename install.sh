#!/usr/bin/env bash
# ClaudeStatsBar installer: merge a statusLine entry into ~/.claude/settings.json.
# Backs the file up first and refuses to clobber an existing status line.
set -euo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SCRIPT="$HERE/statsbar.py"
SETTINGS="${CLAUDE_CONFIG_DIR:-$HOME/.claude}/settings.json"

command -v python3 >/dev/null || { echo "error: python3 not found on PATH" >&2; exit 1; }
[ -f "$SCRIPT" ] || { echo "error: $SCRIPT missing" >&2; exit 1; }
chmod +x "$SCRIPT"

# Prove it runs before touching any config.
if ! echo '{}' | "$SCRIPT" >/dev/null 2>&1; then
  echo "error: $SCRIPT failed a smoke test; not modifying settings" >&2
  exit 1
fi

mkdir -p "$(dirname "$SETTINGS")"
[ -f "$SETTINGS" ] || echo '{}' > "$SETTINGS"

BACKUP="$SETTINGS.bak.$(date +%Y%m%d-%H%M%S)"
cp "$SETTINGS" "$BACKUP"

FORCE="${1:-}"
python3 - "$SETTINGS" "$SCRIPT" "$FORCE" <<'PY'
import json, sys

settings_path, script_path, force = sys.argv[1], sys.argv[2], sys.argv[3]

try:
    with open(settings_path) as f:
        text = f.read().strip() or "{}"
    settings = json.loads(text)
except json.JSONDecodeError as e:
    sys.exit(f"error: {settings_path} is not valid JSON ({e}); fix it first")

if not isinstance(settings, dict):
    sys.exit(f"error: {settings_path} is not a JSON object")

existing = settings.get("statusLine")
if existing and existing.get("command") != script_path and force != "--force":
    sys.exit(
        "error: a different statusLine is already configured:\n"
        f"    {existing.get('command')}\n"
        "Re-run with --force to replace it, or merge the two by hand."
    )

settings["statusLine"] = {"type": "command", "command": script_path, "padding": 0}

with open(settings_path, "w") as f:
    json.dump(settings, f, indent=2)
    f.write("\n")

# Re-read to prove we did not write something unparseable.
with open(settings_path) as f:
    json.load(f)

print(f"statusLine -> {script_path}")
PY

echo "backup: $BACKUP"
echo
echo "Preview:"
echo '{"session_id":"install-preview","cwd":"'"$PWD"'","model":{"display_name":"Opus"},
      "context_window":{"total_input_tokens":186000,"context_window_size":200000,"used_percentage":93},
      "prompt_cache":{"requests":74},"rate_limits":{"five_hour":{"used_percentage":41},
      "seven_day":{"used_percentage":22}}}' | "$SCRIPT"
rm -f "${CLAUDE_CONFIG_DIR:-$HOME/.claude}/.statusline-state/install-preview.json"
echo
echo "Done. Start a new session, or run /hooks once to reload config."
