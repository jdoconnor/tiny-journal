// Tests for the editor logic. No XCTest, so the Command Line Tools are enough. Run with `make test`.
import Cocoa

var count = 0, fails = 0
func check<T: Equatable>(_ name: String, _ expected: T, _ actual: T, line: Int = #line) {
    count += 1
    if expected != actual {
        fails += 1
        print("FAIL \(name) (line \(line))\n  expected: \(String(reflecting: expected))\n  actual:   \(String(reflecting: actual))")
    }
}

let tmp = FileManager.default.temporaryDirectory.appendingPathComponent("tj-tests-\(UUID().uuidString)")
let root = tmp.appendingPathComponent("notes")
setenv("DAILY_DIR", root.path, 1)
setenv("HOME", tmp.path, 1)
unsetenv("DAILY_TEMPLATE")
func write(_ rel: String, _ text: String) -> URL {
    let u = root.appendingPathComponent(rel)
    try! FileManager.default.createDirectory(at: u.deletingLastPathComponent(), withIntermediateDirectories: true)
    try! text.write(to: u, atomically: true, encoding: .utf8)
    return u
}
func read(_ u: URL) -> String { (try? String(contentsOf: u, encoding: .utf8)) ?? "" }
func date(_ s: String) -> Date { Editor.dayFmt.date(from: s)! }
func str(_ d: Date) -> String { Editor.dayFmt.string(from: d) }

_ = NSApplication.shared
let friday = write("2026/02/27.md", "friday note\n")
let editor = Editor(url: friday)
let tv = NSTextView(frame: NSRect(x: 0, y: 0, width: 600, height: 400))
tv.isRichText = false
tv.delegate = editor
editor.textView = tv
editor.defaults = UserDefaults(suiteName: "tiny-journal-tests")!

/// Put `text` in the editor with the caret at the end (or at `caret`).
func setText(_ text: String, caret: Int? = nil) {
    tv.string = text
    tv.setSelectedRange(NSRange(location: caret ?? (text as NSString).length, length: 0))
}
/// Press Return; falls back to a plain newline when the editor does not handle it.
func pressReturn() {
    if !editor.textView(tv, doCommandBy: #selector(NSResponder.insertNewline(_:))) {
        tv.insertText("\n", replacementRange: tv.selectedRange())
    }
}

// MARK: list continuation
for (name, before, after) in [
    ("dash", "- a", "- a\n- "),
    ("star", "* a", "* a\n* "),
    ("indent kept", "  - a", "  - a\n  - "),
    ("number increments", "9. a", "9. a\n10. "),
    ("checkbox starts unchecked", "- [x] a", "- [x] a\n- [ ] "),
    ("empty item ends list", "- a\n- ", "- a\n"),
    ("empty checkbox ends list", "- [ ] ", ""),
    ("plain line", "hello", "hello\n"),
] {
    setText(before); pressReturn()
    check(name, after, tv.string)
}
setText("- ab", caret: 3); pressReturn()
check("mid-line is a plain newline", "- a\nb", tv.string)

// MARK: checkbox toggle
for (name, before, after) in [
    ("check", "- [ ] a", "- [x] a"),
    ("uncheck", "- [x] a", "- [ ] a"),
    ("uppercase X", "- [X] a", "- [ ] a"),
    ("add to list item", "- a", "- [ ] a"),
    ("add to plain line", "a", "- [ ] a"),
    ("keeps indent", "  a", "  - [ ] a"),
] {
    setText(before); editor.toggleCheckbox()
    check(name, after, tv.string)
}
setText("one\n- [ ] two\nthree", caret: 10); editor.toggleCheckbox()
check("only the caret line changes", "one\n- [x] two\nthree", tv.string)

// MARK: highlighting
func attr(_ key: NSAttributedString.Key, of needle: String) -> Any? {
    let r = (tv.string as NSString).range(of: needle)
    return tv.textStorage!.attribute(key, at: r.location, effectiveRange: nil)
}
func color(_ needle: String) -> NSColor? { attr(.foregroundColor, of: needle) as? NSColor }
func font(_ needle: String) -> NSFont? { attr(.font, of: needle) as? NSFont }
setText("# Head\nplain **bold** `code`\n- [ ] open\n- [x] done\n```\n# fenced **no**\n```\n")
editor.highlight()
check("heading color", NSColor.systemPurple, color("Head"))
check("plain color", NSColor.labelColor, color("plain"))
check("bold font", Editor.boldFont, font("bold"))
check("inline code color", NSColor.systemOrange, color("code`"))
check("open box color", NSColor.systemRed, color("[ ]"))
check("done struck", true, attr(.strikethroughStyle, of: "done") != nil)
check("open not struck", true, attr(.strikethroughStyle, of: "open") == nil)
check("fence is code", NSColor.systemOrange, color("# fenced"))
check("no bold inside fence", Editor.baseFont, font("no**"))

let preview = NSTextStorage(string: "# Head\nplain **bold**\n")
Editor.highlight(preview)
check("static highlight styles any storage", NSColor.systemPurple, preview.attribute(.foregroundColor, at: 0, effectiveRange: nil) as? NSColor)

// MARK: links
let doc = "see https://example.com/a, and [site](https://x.org/p) end"
check("bare url", "https://example.com/a", Editor.link(at: 10, in: doc)?.absoluteString)
check("trailing comma excluded", nil, Editor.link(at: 25, in: doc)?.absoluteString)
check("markdown link text", "https://x.org/p", Editor.link(at: 38, in: doc)?.absoluteString)
check("plain text is no link", nil, Editor.link(at: 1, in: doc)?.absoluteString)
check("urls are underlined", true, { () -> Bool in
    let ts = NSTextStorage(string: "go https://a.io now"); Editor.highlight(ts)
    return ts.attribute(.underlineStyle, at: 5, effectiveRange: nil) != nil }())

// MARK: load and save
editor.load(friday)
check("load reads file", "friday note\n", tv.string)
check("caret at end", 12, tv.selectedRange().location)
tv.string = "changed"
editor.saveNow()
check("clean buffer is not written", "friday note\n", read(friday))
editor.textDidChange(Notification(name: NSText.didChangeNotification))
editor.windowDidResignKey(Notification(name: NSWindow.didResignKeyNotification))
check("saved when window loses focus", "changed", read(friday))
tv.string = "again"
editor.textDidChange(Notification(name: NSText.didChangeNotification))
editor.applicationDidResignActive(Notification(name: NSApplication.didResignActiveNotification))
check("saved when app loses focus", "again", read(friday))

// MARK: navigation
check("day of open note", "2026-02-27", str(editor.currentDay!))
check("offset crosses month", "2026-03-02", editor.dayString(offset: 3, from: date("2026-02-27")))

tv.string = "unsaved"
editor.textDidChange(Notification(name: NSText.didChangeNotification))
editor.open(day: "2026-03-02")
check("open saves the previous note", "unsaved", read(friday))
check("open switches note", true, editor.url.path.hasSuffix("/2026/03/02.md"))
check("open creates from template", true, tv.string.hasPrefix("# Monday, March 2, 2026"))

// MARK: command line
func parse(_ a: String...) -> Options? { try? Options.parse(a) }
check("no args is today", Options.Target.day(offset: 0), parse()?.target)
check("file argument", .file("notes.md"), parse("notes.md")?.target)
check("--date", .date("2026-03-02"), parse("--date", "2026-03-02")?.target)
check("signed offset", .day(offset: -2), parse("-2")?.target)
check("flags", true, parse("--calendar", "--dark").map { $0.calendar && $0.appearance == "dark" })
check("unknown flag rejected", nil, parse("--nope")?.target)
check("journal root", root.standardizedFileURL.path, Journal().root.path)

// MARK: palette
func titles(_ q: String) -> [String] { editor.commands(matching: q).map { $0.title } }
let all = titles("")
for t in ["Calendar", "Today", "Yesterday", "Tomorrow", "Previous Day", "Next Day", "Dark Mode", "Light Mode", "System Appearance"] {
    check("command \(t)", true, all.contains(t))
}
check("no files without a query", false, all.contains { $0.hasSuffix(".md") })
check("filter ignores case", "Yesterday", titles("yester").first)
check("typed date comes first", "Open 2026-01-05", titles("2026-01-05").first)
check("typed offset comes first", true, titles("-3").first?.hasSuffix("(-3 days from today)") ?? false)
_ = write("ideas.txt", "x")
_ = write("skip.png", "x")
editor.fileCache = nil
check("finds text files", ["ideas.txt"], titles("ideas"))
check("ignores other files", [], titles("skip"))
check("newest first", ["2026/03/02.md", "2026/02/27.md"], titles("2026/"))

editor.commands(matching: "Previous Day")[0].run()
check("Previous Day is relative to the open note", "2026-03-01", str(editor.currentDay!))
editor.commands(matching: "Next Day")[0].run()
check("Next Day", "2026-03-02", str(editor.currentDay!))

editor.openFile(root.appendingPathComponent("ideas.txt"))
check("root survives opening a non-day file", root.standardizedFileURL.path, editor.browseRoot.standardizedFileURL.path)

check("title of a day note", "2026-02-27", editor.title(for: friday))
check("title of a plain file", "ideas.txt", editor.title(for: root.appendingPathComponent("ideas.txt")))

// MARK: reopening the running app
editor.openFile(root.appendingPathComponent("ideas.txt"))
tv.string = "keep me"
editor.textDidChange(Notification(name: NSText.didChangeNotification))
_ = editor.applicationShouldHandleReopen(NSApplication.shared, hasVisibleWindows: true)
check("reopen shows today", Journal().day(offset: 0), str(editor.currentDay!))
check("reopen saves what was open", "keep me", read(root.appendingPathComponent("ideas.txt")))

// MARK: calendar
let cal = CalendarView(selected: date("2026-03-02"))
check("weeks start Monday", "2026-01-26", str(cal.top))
let shown = (0..<CalendarView.rows * 7).map { str(cal.day(row: $0 / 7, col: $0 % 7)) }
check("previous Friday is visible from Monday the 2nd", true, shown.contains("2026-02-27"))
cal.move(days: -3)
check("moves across the month", "2026-02-27", str(cal.selected))
check("no scroll while in view", "2026-01-26", str(cal.top))
cal.move(days: -70)
check("scrolls back to follow selection", true, cal.top <= cal.selected)
cal.move(days: 140)
check("scrolls forward to follow selection", true, cal.selected < cal.day(row: CalendarView.rows - 1, col: 0))

var picked = ""
let controller = CalendarController(root: root, start: date("2026-02-27")) { picked = str($0) }
check("note url", root.appendingPathComponent("2026/02/27.md").path, controller.url(for: date("2026-02-27")).path)
check("has note", true, controller.view.hasNote(date("2026-02-27")))
check("has no note", false, controller.view.hasNote(date("2026-02-26")))
controller.view.selected = date("2026-02-27")
check("preview shows the note", "unsaved", controller.preview.string)
controller.view.onOpen?(controller.view.selected)
check("open reports the day", "2026-02-27", picked)

try? FileManager.default.removeItem(at: tmp)
print("editor: \(count - fails)/\(count) passed")
exit(fails > 0 ? 1 : 0)
