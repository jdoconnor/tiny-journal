# tiny-journal

Create/open a daily markdown note at `<root>/<yyyy>/<mm>/<dd>.md` from a template.
One bash script, no daemon, no dependencies.

## Install (macOS)

    xcode-select --install     # once, for swiftc
    make && make install       # builds bin/daily-edit, links daily + daily-edit into /usr/local/bin
    export DAILY_DIR=~/Journal # in ~/.zshrc (default: ~/Journal)

`daily` opens notes in `daily-edit`, a ~200-line native AppKit editor (no web view, no runtime):
- Enter in a `- [ ]`, `-`, `*` or `1.` list starts the next item; Enter on an empty item ends the list
- Cmd-Return toggles `[ ]`/`[x]` (adds a checkbox if the line has none)
- Cmd-Shift-P opens a command palette: Today, Yesterday, Tomorrow, Previous/Next Day, a typed date (`2026-12-25`) or offset (`-3`), and any `.md`/`.txt` file under the notes root (type part of its path)
- markdown highlighting: headings, bold/italic/strike, `code` and fences, links, quotes, list markers, open (red) and done (dim, struck) checkboxes
- Calendar view (palette > Calendar): weeks scroll continuously across month boundaries, dots mark days with notes, arrows move, Enter opens (creating from the template), T jumps to today; the selected day's note previews below
- one window only: running `daily` again (or `tiny-journal --today`) reuses the open editor and switches its note
- autosaves 0.5s after you stop typing and whenever the window or app loses focus; Cmd-W / Cmd-Q quits

Set `DAILY_EDITOR` (e.g. `nvim`, `code -w`) to use something else.

## Test

    make test        # script tests (bash) + editor logic tests (Swift, no XCTest needed)

## Use

    daily            # today
    daily -1         # yesterday
    daily +1         # tomorrow
    daily 2026-12-25
    daily --today | --yesterday | --tomorrow
    daily --date 2026-12-25 | --offset -3
    daily --calendar # open with the calendar view (also palette > Calendar)
    daily --dark | --light | --system   # appearance, remembered (default: follows macOS)
    daily --path     # print path only (combine with any of the above)

`make install` also links `tiny-journal` (same script), so a launcher can run `tiny-journal --today`.

## Template

Copy `template.md` to `~/.config/daily/template.md` to customise. Placeholders:
`{{date}}` (2026-12-19), `{{weekday}}`, `{{pretty}}`, and `{{carryover}}`
(unchecked `- [ ]` items from your most recent earlier note).

## Launchers (tinycast / Raycast-style)

`bin/daily` carries a Raycast-style script-command header (optional argument: offset or date),
so it should work from any launcher that runs those. Otherwise point the launcher at `daily`.
