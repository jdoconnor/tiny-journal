# tiny-journal

Create/open a daily markdown note at `<root>/<yyyy>/<mm>/<dd>.md` from a template.
One small native binary (Swift + AppKit): no daemon, no web view, no dependencies.

## Install (macOS)

    xcode-select --install     # once, for swiftc
    make install               # ~/Applications/Tiny Journal.app, plus daily and tiny-journal in ~/bin
    export DAILY_DIR=~/Journal # in ~/.zshrc (default: ~/Journal)

Change the locations with `make install APPDIR=/Applications PREFIX=/usr/local`.
Opening the app from Finder, the Dock or a launcher shows today's note, even if it is already running. Apps opened that way do not read
`~/.zshrc`, so `DAILY_DIR` and friends apply only to the `daily` command.

## Editor

- Cmd-Shift-P opens a command palette: Today, Yesterday, Tomorrow, Previous/Next Day, Calendar, appearance, a typed date (`2026-12-25`) or offset (`-3`), and any `.md`/`.txt` file under the notes root or the open file's folder (type part of its path)
- Calendar: weeks scroll continuously across month boundaries, dots mark days with notes, arrows move, Enter opens (creating from the template), T jumps to today; the selected day's note previews below, with the same highlighting as the editor
- Enter in a `- [ ]`, `-`, `*` or `1.` list starts the next item; Enter on an empty item ends the list
- Cmd-Return toggles `[ ]`/`[x]` (adds a checkbox if the line has none)
- Monospaced font throughout (editor, palette, calendar)
- Markdown highlighting: headings, bold/italic/strike, `code` and fences, links, quotes, list markers, open (red) and done (dim, struck) checkboxes
- Cmd-click a URL (bare, or the target of a `[text](url)` link) to open it; URLs are underlined
- One window: running `daily` again reuses the open editor
- Autosaves 0.5s after you stop typing and when focus is lost; Cmd-W / Cmd-Q quits

Set `DAILY_EDITOR` (e.g. `nvim`, `code -w`) to use another editor.

## Use

    daily                    # today (tiny-journal is the same command)
    daily notes.txt          # edit any text file
    daily -1 | +1            # yesterday / tomorrow
    daily --today | --yesterday | --tomorrow
    daily --date 2026-12-25 | --offset -3
    daily --calendar         # open with the calendar showing
    daily --dark | --light | --system   # appearance, remembered
    daily --path ...         # print the path only

A bare date is now a file name: use `--date` for that day's note.

## Test

    make test

## Template

Copy `template.md` to `~/.config/daily/template.md` to customise. Placeholders:
`{{date}}` (2026-12-19), `{{weekday}}`, `{{pretty}}`, and `{{carryover}}`
(unchecked `- [ ]` items from your most recent earlier note).

## Launchers (Raycast / TinyCast)

Add the `launchers/` folder as a script command directory, or point the launcher at
`daily --today`.
