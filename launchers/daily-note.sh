#!/usr/bin/env bash
# Raycast / TinyCast script command. Needs `make install` (links ~/bin/daily).
#
# @raycast.schemaVersion 1
# @raycast.title Daily Note
# @raycast.mode silent
# @raycast.packageName Notes
# @raycast.argument1 { "type": "text", "placeholder": "offset or YYYY-MM-DD", "optional": true }

daily="$HOME/bin/daily"
case "${1:-}" in
  "")          args=(--today) ;;
  ????-??-??)  args=(--date "$1") ;;
  *)           args=(--offset "$1") ;;
esac
# Check the argument first so mistakes show up in the launcher, then leave the editor running.
"$daily" --path "${args[@]}" >/dev/null || exit
nohup "$daily" "${args[@]}" >/dev/null 2>&1 &
