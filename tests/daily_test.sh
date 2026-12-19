#!/usr/bin/env bash
# Tests for bin/daily. Everything runs in a throwaway HOME and notes dir.
set -uo pipefail

REPO="$(cd "$(dirname "$0")/.." && pwd)"
DAILY="$REPO/bin/daily"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
export HOME="$TMP/home" DAILY_DIR="$TMP/notes"
unset DAILY_TEMPLATE DAILY_EDITOR DAILY_CALENDAR DAILY_APPEARANCE
mkdir -p "$HOME"

fails=0 count=0
check() { # name expected actual
  count=$((count + 1))
  [[ "$2" == "$3" ]] || { fails=$((fails + 1)); printf 'FAIL %s\n  expected: %s\n  actual:   %s\n' "$1" "$2" "$3"; }
}
day() { # offset from today, as yyyy/mm/dd
  date -v"${1}d" +%Y/%m/%d 2>/dev/null || date -d "${1} day" +%Y/%m/%d
}
path_of() { "$DAILY" --path "$@"; }

# --- which day each argument selects -----------------------------------------
today="$DAILY_DIR/$(day +0).md"
yesterday="$DAILY_DIR/$(day -1).md"
tomorrow="$DAILY_DIR/$(day +1).md"
check "no argument" "$today" "$(path_of)"
check "--today" "$today" "$(path_of --today)"
check "--yesterday" "$yesterday" "$(path_of --yesterday)"
check "--tomorrow" "$tomorrow" "$(path_of --tomorrow)"
check "-1" "$yesterday" "$(path_of -1)"
check "+1" "$tomorrow" "$(path_of +1)"
check "bare 1 is forward" "$tomorrow" "$(path_of 1)"
check "--offset -3" "$DAILY_DIR/$(day -3).md" "$(path_of --offset -3)"
check "positional date" "$DAILY_DIR/2026/03/02.md" "$(path_of 2026-03-02)"
check "--date" "$DAILY_DIR/2026/03/02.md" "$(path_of --date 2026-03-02)"
check "--path after switch" "$today" "$("$DAILY" --today --path)"

# --- errors ------------------------------------------------------------------
for bad in "--bogus" "nonsense" "--date" "--offset"; do
  "$DAILY" --path "$bad" >/dev/null 2>&1; check "exit status for $bad" 2 $?
done
check "--help" "daily - create/open" "$("$DAILY" --help | head -1 | cut -c1-19)"

# --- templates and carryover -------------------------------------------------
rm -rf "$DAILY_DIR"
f="$(path_of 2026-03-06)"
check "pretty date" "# Friday, March 6, 2026" "$(head -1 "$f")"
printf -- '- [ ] open one\n- [x] done one\n  * [ ] nested open\n- [ ] \n' > "$f"
f="$(path_of 2026-03-09)"
check "carries open todo" 1 "$(grep -c 'open one' "$f")"
check "carries nested todo" 1 "$(grep -c '  \* \[ \] nested open' "$f")"
check "drops done todo" 0 "$(grep -c 'done one' "$f")"

echo "my edits" > "$f"
path_of 2026-03-09 >/dev/null
check "existing note untouched" "my edits" "$(cat "$f")"

mkdir -p "$HOME/.config/daily"
printf '{{date}} {{weekday}}\n' > "$HOME/.config/daily/template.md"
check "user template" "2026-04-01 Wednesday" "$(cat "$(path_of 2026-04-01)")"
printf 'env {{date}}\n' > "$TMP/env.md"
check "DAILY_TEMPLATE wins" "env 2026-04-02" "$(cat "$(DAILY_TEMPLATE="$TMP/env.md" path_of 2026-04-02)")"
DAILY_TEMPLATE="$TMP/missing.md" "$DAILY" --path 2026-04-03 >/dev/null 2>&1
check "missing template fails" 1 $?
rm "$HOME/.config/daily/template.md"

# --- editor launch -----------------------------------------------------------
cat > "$TMP/editor" <<'EOF'
#!/bin/sh
echo "$1|${DAILY_CALENDAR:-}|${DAILY_APPEARANCE:-}"
EOF
chmod +x "$TMP/editor"
export DAILY_EDITOR="$TMP/editor"
check "editor gets file" "$today||" "$("$DAILY")"
check "--calendar" "$today|1|" "$("$DAILY" --calendar)"
for mode in dark light system; do
  check "--$mode" "$today||$mode" "$("$DAILY" --$mode)"
done

ln -s "$DAILY" "$TMP/tiny-journal"
check "symlinked as tiny-journal" "$today||" "$("$TMP/tiny-journal" --today)"

echo "daily: $((count - fails))/$count passed"
exit $((fails > 0))
