#!/usr/bin/env bash
# End-to-end tests for the bin/daily command line. Everything runs in a throwaway HOME and notes dir.
set -uo pipefail

REPO="$(cd "$(dirname "$0")/.." && pwd)"
DAILY="$REPO/bin/daily"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
export HOME="$TMP/home" DAILY_DIR="$TMP/notes"
unset DAILY_TEMPLATE DAILY_EDITOR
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
check "--offset -3" "$DAILY_DIR/$(day -3).md" "$(path_of --offset -3)"
check "--date" "$DAILY_DIR/2026/03/02.md" "$(path_of --date 2026-03-02)"
check "--path after switch" "$today" "$("$DAILY" --today --path)"

# --- files -------------------------------------------------------------------
mkdir -p "$TMP/work"
cd "$TMP/work" || exit 1
# macOS reports /var and /private/var for the same folder
norm() { sed 's#^/private##'; }
here="$(pwd -P | norm)"
file_of() { path_of "$@" 2>/dev/null | norm; }
check "relative file" "$here/list.txt" "$(file_of list.txt)"
check "--path does not create a file" no "$([[ -e list.txt ]] && echo yes || echo no)"
check "bare number is a file" "$here/1" "$(file_of 1)"
check "date-like name is a file" "$here/2026-03-02" "$(file_of 2026-03-02)"
check "date-like name warns" 1 "$(path_of 2026-03-02 2>&1 >/dev/null | grep -c -- '--date 2026-03-02')"
check "-- allows a leading dash" "$here/-x" "$(file_of -- -x)"
echo hi > real.md
ln -s real.md link.md
check "symlink resolves to its target" "$here/real.md" "$(file_of link.md)"
printf '\xff\xfe\x00' > binary.dat

# --- errors ------------------------------------------------------------------
status() { "$DAILY" --path "$@" >/dev/null 2>&1; echo $?; }
check "unknown option" 2 "$(status --bogus)"
check "--date without value" 2 "$(status --date)"
check "--offset without value" 2 "$(status --offset)"
check "impossible date" 2 "$(status --date 2026-02-30)"
check "bad offset" 2 "$(status --offset x)"
check "two files" 2 "$(status a b)"
check "file and day" 2 "$(status --today a)"
check "directory" 1 "$(status .)"
check "non-text file" 1 "$(status binary.dat)"
check "--help" "daily - edit today's" "$("$DAILY" --help | head -1 | cut -c1-20)"

# --- templates and carryover -------------------------------------------------
rm -rf "$DAILY_DIR"
f="$(path_of --date 2026-03-06)"
check "pretty date" "# Friday, March 6, 2026" "$(head -1 "$f")"
printf -- '- [ ] open one\n- [x] done one\n  * [ ] nested open\n- [ ] \n' > "$f"
f="$(path_of --date 2026-03-09)"
check "carries open todo" 1 "$(grep -c 'open one' "$f")"
check "carries nested todo" 1 "$(grep -c '  \* \[ \] nested open' "$f")"
check "drops done todo" 0 "$(grep -c 'done one' "$f")"

echo "my edits" > "$f"
path_of --date 2026-03-09 >/dev/null
check "existing note untouched" "my edits" "$(cat "$f")"

mkdir -p "$HOME/.config/daily"
printf '{{date}} {{weekday}}\n' > "$HOME/.config/daily/template.md"
check "user template" "2026-04-01 Wednesday" "$(cat "$(path_of --date 2026-04-01)")"
printf 'env {{date}}\n' > "$TMP/env.md"
check "DAILY_TEMPLATE wins" "env 2026-04-02" "$(cat "$(DAILY_TEMPLATE="$TMP/env.md" path_of --date 2026-04-02)")"
DAILY_TEMPLATE="$TMP/missing.md" "$DAILY" --path --date 2026-04-03 >/dev/null 2>&1
check "missing template fails" 1 $?
rm "$HOME/.config/daily/template.md"

# --- editor launch -----------------------------------------------------------
cat > "$TMP/editor" <<'EOF'
#!/bin/sh
echo "$*"
EOF
chmod +x "$TMP/editor"
export DAILY_EDITOR="$TMP/editor"
check "editor gets file" "$today" "$("$DAILY")"
check "editor command with arguments" "-w $today" "$(DAILY_EDITOR="$TMP/editor -w" "$DAILY")"
check "file name with spaces" "$here/a b.txt" "$("$DAILY" "a b.txt" | norm)"

# --- installed app -----------------------------------------------------------
make -s -C "$REPO" install APPDIR="$TMP/Apps" PREFIX="$TMP/prefix" >/dev/null 2>&1
check "make install" 0 $?
rm -f "$HOME/.config/daily/template.md"
check "installed command uses bundled template" "# Sunday, May 3, 2026" \
  "$(head -1 "$("$TMP/prefix/bin/tiny-journal" --path --date 2026-05-03)")"

ln -s "$DAILY" "$TMP/tiny-journal"
check "symlinked as tiny-journal" "$today" "$("$TMP/tiny-journal" --today)"

echo "daily: $((count - fails))/$count passed"
exit $((fails > 0))
