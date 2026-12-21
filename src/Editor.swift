// A tiny markdown note editor with VS Code-style list continuation.
import Cocoa

// MARK: command palette (Cmd-Shift-P)
struct Command { let title: String; let run: () -> Void }

final class PalettePanel: NSPanel { override var canBecomeKey: Bool { true } }

final class Palette: NSObject, NSTextFieldDelegate, NSTableViewDataSource, NSTableViewDelegate, NSWindowDelegate {
    let provider: (String) -> [Command]
    let panel: PalettePanel
    let field = NSTextField()
    let table = NSTableView()
    var shown: [Command] = []

    init(provider: @escaping (String) -> [Command]) {
        self.provider = provider
        panel = PalettePanel(contentRect: NSRect(x: 0, y: 0, width: 480, height: 260),
                             styleMask: [.titled, .fullSizeContentView], backing: .buffered, defer: false)
        super.init()
        panel.titleVisibility = .hidden
        panel.titlebarAppearsTransparent = true
        panel.isFloatingPanel = true
        panel.delegate = self

        field.frame = NSRect(x: 12, y: 220, width: 456, height: 28)
        field.placeholderString = "Command, date (YYYY-MM-DD, -3), or file name"
        field.font = NSFont.monospacedSystemFont(ofSize: 16, weight: .regular)
        field.focusRingType = .none
        field.delegate = self

        let col = NSTableColumn(identifier: NSUserInterfaceItemIdentifier("c")); col.width = 456
        table.addTableColumn(col)
        table.headerView = nil
        table.dataSource = self; table.delegate = self
        table.target = self; table.action = #selector(runSelected)
        let scroll = NSScrollView(frame: NSRect(x: 0, y: 0, width: 480, height: 210))
        scroll.documentView = table
        scroll.hasVerticalScroller = true
        scroll.drawsBackground = false

        let content = NSView(frame: NSRect(x: 0, y: 0, width: 480, height: 260))
        content.addSubview(field); content.addSubview(scroll)
        panel.contentView = content
    }

    func show(over parent: NSWindow) {
        field.stringValue = ""
        refresh()
        let f = parent.frame
        panel.setFrameOrigin(NSPoint(x: f.midX - 240, y: f.maxY - 300))
        panel.makeKeyAndOrderFront(nil)
        panel.makeFirstResponder(field)
    }

    func refresh() {
        shown = provider(field.stringValue)
        table.reloadData()
        if !shown.isEmpty { table.selectRowIndexes(IndexSet(integer: 0), byExtendingSelection: false) }
    }

    func controlTextDidChange(_ n: Notification) { refresh() }

    func control(_ c: NSControl, textView: NSTextView, doCommandBy sel: Selector) -> Bool {
        switch sel {
        case #selector(NSResponder.moveDown(_:)): move(1); return true
        case #selector(NSResponder.moveUp(_:)): move(-1); return true
        case #selector(NSResponder.insertNewline(_:)): runSelected(); return true
        case #selector(NSResponder.cancelOperation(_:)): panel.close(); return true
        default: return false
        }
    }

    func move(_ d: Int) {
        guard !shown.isEmpty else { return }
        let r = min(max(table.selectedRow + d, 0), shown.count - 1)
        table.selectRowIndexes(IndexSet(integer: r), byExtendingSelection: false)
        table.scrollRowToVisible(r)
    }

    @objc func runSelected() {
        let r = table.selectedRow
        guard r >= 0, r < shown.count else { return }
        let cmd = shown[r]
        panel.close()
        cmd.run()
    }

    func windowDidResignKey(_ n: Notification) { panel.close() }
    func numberOfRows(in tv: NSTableView) -> Int { shown.count }
    func tableView(_ tv: NSTableView, viewFor col: NSTableColumn?, row: Int) -> NSView? {
        let t = NSTextField(labelWithString: shown[row].title)
        t.font = NSFont.monospacedSystemFont(ofSize: 14, weight: .regular)
        return t
    }
}

// MARK: calendar (palette: "Calendar")
/// Weeks run Monday-Sunday and scroll continuously, so a week that straddles two months is never split.
final class CalendarView: NSView {
    static let rows = 8, cellW: CGFloat = 76, cellH: CGFloat = 34, headH: CGFloat = 22
    var cal: Calendar = { var c = Calendar(identifier: .gregorian); c.firstWeekday = 2; return c }()
    var selected: Date { didSet { scrollIntoView(); needsDisplay = true; onSelect?(selected) } }
    var top: Date = Date()
    var hasNote: (Date) -> Bool = { _ in false }
    var onSelect: ((Date) -> Void)?
    var onOpen: ((Date) -> Void)?
    var onClose: (() -> Void)?
    override var isFlipped: Bool { true }
    override var acceptsFirstResponder: Bool { true }

    init(selected: Date) {
        self.selected = selected
        super.init(frame: NSRect(x: 0, y: 0, width: CalendarView.cellW * 7, height: CalendarView.headH + CalendarView.cellH * CGFloat(CalendarView.rows)))
        top = weekStart(selected, minusWeeks: 5)
    }
    required init?(coder: NSCoder) { fatalError() }

    func weekStart(_ d: Date, minusWeeks w: Int = 0) -> Date {
        let ws = cal.dateInterval(of: .weekOfYear, for: d)?.start ?? d
        return cal.date(byAdding: .weekOfYear, value: -w, to: ws) ?? ws
    }
    func day(row: Int, col: Int) -> Date { cal.date(byAdding: .day, value: row * 7 + col, to: top)! }

    func scrollIntoView() {
        let weeks = cal.dateComponents([.weekOfYear], from: top, to: weekStart(selected)).weekOfYear ?? 0
        if weeks < 1 { top = weekStart(selected, minusWeeks: 1) }
        else if weeks > CalendarView.rows - 2 { top = weekStart(selected, minusWeeks: CalendarView.rows - 2) }
    }

    func move(days: Int) { selected = cal.date(byAdding: .day, value: days, to: selected) ?? selected }

    override func keyDown(with e: NSEvent) {
        switch e.keyCode {
        case 123: move(days: -1)
        case 124: move(days: 1)
        case 125: move(days: 7)
        case 126: move(days: -7)
        case 116: move(days: -28)          // page up
        case 121: move(days: 28)           // page down
        case 36, 76: onOpen?(selected)
        case 53: onClose?()
        default:
            if e.charactersIgnoringModifiers?.lowercased() == "t" { selected = Date() } else { super.keyDown(with: e) }
        }
    }

    override func mouseDown(with e: NSEvent) {
        let p = convert(e.locationInWindow, from: nil)
        guard p.y >= CalendarView.headH else { return }
        let col = Int(p.x / CalendarView.cellW), row = Int((p.y - CalendarView.headH) / CalendarView.cellH)
        guard (0..<7).contains(col), (0..<CalendarView.rows).contains(row) else { return }
        selected = day(row: row, col: col)
        if e.clickCount >= 2 { onOpen?(selected) }
    }

    override func draw(_ dirty: NSRect) {
        let W = CalendarView.cellW, H = CalendarView.cellH, HH = CalendarView.headH
        let small: [NSAttributedString.Key: Any] = [.font: NSFont.monospacedSystemFont(ofSize: 10, weight: .medium), .foregroundColor: NSColor.secondaryLabelColor]
        for (i, n) in ["Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun"].enumerated() {
            (n as NSString).draw(at: NSPoint(x: CGFloat(i) * W + 8, y: 5), withAttributes: small)
        }
        let today = Date()
        for r in 0..<CalendarView.rows {
            for c in 0..<7 {
                let d = day(row: r, col: c)
                let rect = NSRect(x: CGFloat(c) * W, y: HH + CGFloat(r) * H, width: W, height: H).insetBy(dx: 1, dy: 1)
                let comp = cal.dateComponents([.month, .day], from: d)
                // Alternate months get a tinted background so the boundary is obvious.
                if (comp.month ?? 0) % 2 == 0 { NSColor.quaternaryLabelColor.setFill() } else { NSColor.clear.setFill() }
                NSBezierPath(roundedRect: rect, xRadius: 4, yRadius: 4).fill()
                let isSel = cal.isDate(d, inSameDayAs: selected)
                if isSel {
                    NSColor.controlAccentColor.withAlphaComponent(0.85).setFill()
                    NSBezierPath(roundedRect: rect, xRadius: 4, yRadius: 4).fill()
                } else if cal.isDate(d, inSameDayAs: today) {
                    NSColor.controlAccentColor.setStroke()
                    let b = NSBezierPath(roundedRect: rect.insetBy(dx: 0.5, dy: 0.5), xRadius: 4, yRadius: 4); b.lineWidth = 1.5; b.stroke()
                }
                let note = hasNote(d)
                let label = comp.day == 1
                    ? { let f = DateFormatter(); f.dateFormat = "MMM d"; return f.string(from: d) }() : "\(comp.day ?? 0)"
                let color: NSColor = isSel ? .white : (note ? .labelColor : .tertiaryLabelColor)
                let font = NSFont.monospacedSystemFont(ofSize: 13, weight: note || comp.day == 1 ? .bold : .regular)
                (label as NSString).draw(at: NSPoint(x: rect.minX + 6, y: rect.minY + 4), withAttributes: [.font: font, .foregroundColor: color])
                if note {
                    (isSel ? NSColor.white : NSColor.controlAccentColor).setFill()
                    NSBezierPath(ovalIn: NSRect(x: rect.minX + 7, y: rect.maxY - 9, width: 5, height: 5)).fill()
                }
            }
        }
    }
}

final class CalendarController: NSObject, NSWindowDelegate {
    let panel = PalettePanel(contentRect: NSRect(x: 0, y: 0, width: 560, height: 560),
                             styleMask: [.titled, .fullSizeContentView], backing: .buffered, defer: false)
    let view: CalendarView
    let title = NSTextField(labelWithString: "")
    let preview = NSTextView()
    let root: URL
    let onOpen: (Date) -> Void
    static let fmt: DateFormatter = { let f = DateFormatter(); f.dateFormat = "EEEE, MMMM d, yyyy"; return f }()

    func url(for d: Date) -> URL {
        let c = Calendar.current.dateComponents([.year, .month, .day], from: d)
        return root.appendingPathComponent(String(format: "%04d/%02d/%02d.md", c.year!, c.month!, c.day!))
    }

    init(root: URL, start: Date, onOpen: @escaping (Date) -> Void) {
        self.root = root; self.onOpen = onOpen
        view = CalendarView(selected: start)
        super.init()
        panel.titleVisibility = .hidden
        panel.titlebarAppearsTransparent = true
        panel.isFloatingPanel = true
        panel.delegate = self

        let content = NSView(frame: panel.frame)
        view.frame.origin = NSPoint(x: (560 - view.frame.width) / 2, y: 560 - 38 - view.frame.height)
        title.font = NSFont.monospacedSystemFont(ofSize: 12, weight: .semibold)
        title.frame = NSRect(x: 14, y: 560 - 32, width: 530, height: 20)
        let scroll = NSScrollView(frame: NSRect(x: 14, y: 14, width: 532, height: view.frame.origin.y - 24))
        preview.isEditable = false
        preview.font = NSFont.monospacedSystemFont(ofSize: 12, weight: .regular)
        preview.drawsBackground = false
        preview.autoresizingMask = [.width]
        scroll.documentView = preview
        scroll.hasVerticalScroller = true
        scroll.drawsBackground = false
        scroll.borderType = .lineBorder
        content.addSubview(title); content.addSubview(view); content.addSubview(scroll)
        panel.contentView = content

        view.hasNote = { [unowned self] d in FileManager.default.fileExists(atPath: self.url(for: d).path) }
        view.onSelect = { [unowned self] d in self.update(d) }
        view.onOpen = { [unowned self] d in self.panel.close(); self.onOpen(d) }
        view.onClose = { [unowned self] in self.panel.close() }
    }

    func update(_ d: Date) {
        title.stringValue = CalendarController.fmt.string(from: d) + "   (Enter opens, arrows move, T = today)"
        let text = try? String(contentsOf: url(for: d), encoding: .utf8)
        preview.string = text ?? "No note for this day yet. Enter creates it from the template."
        if text != nil, let ts = preview.textStorage { Editor.highlight(ts) }
        else { preview.textColor = .secondaryLabelColor }
        preview.scrollToBeginningOfDocument(nil)
    }

    func show(over parent: NSWindow) {
        update(view.selected)
        let f = parent.frame
        panel.setFrameOrigin(NSPoint(x: f.midX - 280, y: max(40, f.maxY - 580)))
        panel.makeKeyAndOrderFront(nil)
        panel.makeFirstResponder(view)
    }

    func windowDidResignKey(_ n: Notification) { panel.close() }
}

/// Cmd-click opens the link under the pointer; a plain click edits as usual.
final class JournalTextView: NSTextView {
    override func mouseDown(with e: NSEvent) {
        if e.modifierFlags.contains(.command), let lm = layoutManager, let tc = textContainer, !string.isEmpty {
            let p = convert(e.locationInWindow, from: nil)
            let o = textContainerOrigin
            var fraction: CGFloat = 0
            let i = lm.characterIndex(for: NSPoint(x: p.x - o.x, y: p.y - o.y), in: tc, fractionOfDistanceBetweenInsertionPoints: &fraction)
            if fraction < 1, let url = Editor.link(at: i, in: string) { NSWorkspace.shared.open(url); return }
        }
        super.mouseDown(with: e)
    }
}

final class Editor: NSObject, NSApplicationDelegate, NSWindowDelegate, NSTextViewDelegate {
    var url: URL
    var palette: Palette!
    var window: NSWindow!
    var textView: NSTextView!
    var saveTimer: Timer?
    var dirty = false

    let showCalendarOnLaunch: Bool
    let launchAppearance: String
    /// Remembered settings. Named, so the app bundle and a bare binary share them.
    var defaults = UserDefaults(suiteName: "io.github.jdoconnor.tiny-journal") ?? .standard

    init(url: URL, showCalendarOnLaunch: Bool = false, appearance: String = "") {
        self.url = url
        self.showCalendarOnLaunch = showCalendarOnLaunch
        launchAppearance = appearance
    }

    // MARK: setup
    func applicationDidFinishLaunching(_ n: Notification) {
        buildMenu()
        palette = Palette { [weak self] q in self?.commands(matching: q) ?? [] }
        let scroll = NSScrollView(frame: NSRect(x: 0, y: 0, width: 640, height: 720))
        scroll.hasVerticalScroller = true
        scroll.autohidesScrollers = true
        scroll.drawsBackground = false

        let tv = JournalTextView(frame: scroll.bounds)
        tv.autoresizingMask = [.width]
        tv.isRichText = false
        tv.allowsUndo = true
        tv.font = NSFont.monospacedSystemFont(ofSize: 14, weight: .regular)
        tv.textContainerInset = NSSize(width: 14, height: 12)
        tv.isAutomaticQuoteSubstitutionEnabled = false
        tv.isAutomaticDashSubstitutionEnabled = false
        tv.isAutomaticTextReplacementEnabled = false
        tv.isAutomaticSpellingCorrectionEnabled = false
        tv.isContinuousSpellCheckingEnabled = false
        tv.isVerticallyResizable = true
        tv.isHorizontallyResizable = false
        tv.textContainer?.widthTracksTextView = true
        tv.delegate = self
        scroll.documentView = tv
        textView = tv

        load(url)

        window = NSWindow(contentRect: scroll.frame,
                          styleMask: [.titled, .closable, .resizable, .miniaturizable],
                          backing: .buffered, defer: false)
        window.contentView = scroll
        window.title = title(for: url)
        window.delegate = self
        window.setFrameAutosaveName("DailyEditWindow")
        if !window.setFrameUsingName("DailyEditWindow") { window.center() }
        window.makeKeyAndOrderFront(nil)
        window.makeFirstResponder(tv)
        NSApp.activate(ignoringOtherApps: true)
        if showCalendarOnLaunch { DispatchQueue.main.async { self.showCalendar() } }
        setAppearance(launchAppearance.isEmpty ? (defaults.string(forKey: "appearance") ?? "system") : launchAppearance,
                      remember: !launchAppearance.isEmpty)
        // Single window: later launches hand their file to this instance and exit.
        DistributedNotificationCenter.default().addObserver(
            self, selector: #selector(handoff(_:)), name: Editor.handoffName, object: nil)
    }

    /// "system" (default), "light" or "dark"; remembered across launches.
    func setAppearance(_ mode: String, remember: Bool = true) {
        switch mode {
        case "dark": NSApp.appearance = NSAppearance(named: .darkAqua)
        case "light": NSApp.appearance = NSAppearance(named: .aqua)
        default: NSApp.appearance = nil
        }
        if remember { defaults.set(mode, forKey: "appearance") }
        highlight()
    }
    @objc func useDark() { setAppearance("dark") }
    @objc func useLight() { setAppearance("light") }
    @objc func useSystem() { setAppearance("system") }

    static let handoffName = Notification.Name("tiny-journal.open")

    @objc func handoff(_ n: Notification) {
        guard let path = n.userInfo?["path"] as? String else { return }
        saveNow()
        calendarController?.panel.close()
        palette.panel.close()
        rootOverride = nil
        load(URL(fileURLWithPath: path))
        if window.isMiniaturized { window.deminiaturize(nil) }
        window.makeKeyAndOrderFront(nil)
        window.makeFirstResponder(textView)
        NSApp.activate(ignoringOtherApps: true)
        if let a = n.userInfo?["appearance"] as? String, !a.isEmpty { setAppearance(a) }
        if n.userInfo?["calendar"] as? String == "1" { showCalendar() }
    }

    func load(_ u: URL) {
        url = u
        saveTimer?.invalidate()
        dirty = false
        textView.string = (try? String(contentsOf: u, encoding: .utf8)) ?? ""
        textView.undoManager?.removeAllActions()
        // Cursor at end of the file, ready to type.
        textView.setSelectedRange(NSRange(location: (textView.string as NSString).length, length: 0))
        window?.title = title(for: u)
        highlight()
        textView.scrollRangeToVisible(textView.selectedRange())
    }

    // MARK: navigation between days
    static let dayFmt = Journal.dayFmt

    /// Date of the open note, from its <yyyy>/<mm>/<dd>.md path.
    var currentDay: Date? {
        let p = url.pathComponents.suffix(3).joined(separator: "-").replacingOccurrences(of: ".md", with: "")
        return Journal.date(p)
    }

    func dayString(offset n: Int, from base: Date) -> String {
        Editor.dayFmt.string(from: Calendar.current.date(byAdding: .day, value: n, to: base) ?? base)
    }

    var journal = Journal()

    func open(day: String) {
        saveNow()
        guard let u = try? journal.note(day: day) else { NSSound.beep(); return }
        load(u)
    }

    func commands(matching q: String) -> [Command] {
        let today = Date()
        var all: [Command] = [
            Command(title: "Calendar") { [weak self] in self?.showCalendar() },
            Command(title: "Dark Mode") { [weak self] in self?.setAppearance("dark") },
            Command(title: "Light Mode") { [weak self] in self?.setAppearance("light") },
            Command(title: "System Appearance") { [weak self] in self?.setAppearance("system") },
            Command(title: "Today") { [weak self] in self?.open(day: self!.dayString(offset: 0, from: today)) },
            Command(title: "Yesterday") { [weak self] in self?.open(day: self!.dayString(offset: -1, from: today)) },
            Command(title: "Tomorrow") { [weak self] in self?.open(day: self!.dayString(offset: 1, from: today)) },
            Command(title: "Previous Day") { [weak self] in
                guard let s = self else { return }; s.open(day: s.dayString(offset: -1, from: s.currentDay ?? today)) },
            Command(title: "Next Day") { [weak self] in
                guard let s = self else { return }; s.open(day: s.dayString(offset: 1, from: s.currentDay ?? today)) },
        ]
        let query = q.trimmingCharacters(in: .whitespaces)
        if query.isEmpty { return all }
        // A typed date or offset becomes its own command, offered first.
        var typed: [Command] = []
        if query.range(of: #"^\d{4}-\d{2}-\d{2}$"#, options: .regularExpression) != nil, Editor.dayFmt.date(from: query) != nil {
            typed.append(Command(title: "Open \(query)") { [weak self] in self?.open(day: query) })
        } else if query.range(of: #"^[+-]?\d+$"#, options: .regularExpression) != nil, let n = Int(query) {
            let d = dayString(offset: n, from: today)
            typed.append(Command(title: "Open \(d) (\(query) days from today)") { [weak self] in self?.open(day: d) })
        }
        all = all.filter { $0.title.range(of: query, options: .caseInsensitive) != nil }
        // Files under the notes root, matched on their relative path.
        let files = noteFiles().filter { $0.rel.range(of: query, options: .caseInsensitive) != nil }.prefix(50)
            .map { f in Command(title: f.rel) { [weak self] in self?.openFile(f.url) } }
        return typed + all + files
    }

    // MARK: browsing files
    var fileCache: [(rel: String, url: URL)]?

    /// Notes root: three levels above a <root>/<yyyy>/<mm>/<dd>.md note, else the file's own folder.
    var rootOverride: URL?
    var browseRoot: URL {
        let dir = url.deletingLastPathComponent()
        if currentDay != nil { rootOverride = dir.deletingLastPathComponent().deletingLastPathComponent() }
        return rootOverride ?? dir
    }

    /// Text files under the root, newest path first (so recent days lead).
    func noteFiles() -> [(rel: String, url: URL)] {
        if let c = fileCache { return c }
        let root = browseRoot.standardizedFileURL
        var out: [(rel: String, url: URL)] = []
        if let en = FileManager.default.enumerator(at: root, includingPropertiesForKeys: [.isRegularFileKey],
                                                   options: [.skipsHiddenFiles, .skipsPackageDescendants]) {
            for case let u as URL in en where ["md", "markdown", "txt"].contains(u.pathExtension.lowercased()) {
                let rel = u.standardizedFileURL.path.replacingOccurrences(of: root.path + "/", with: "")
                out.append((rel, u))
            }
        }
        out.sort { $0.rel > $1.rel }
        fileCache = out
        return out
    }

    func openFile(_ u: URL) {
        saveNow()
        load(u)
    }

    var calendarController: CalendarController?
    @objc func showCalendar() {
        let c = CalendarController(root: journal.root, start: currentDay ?? Date()) { [weak self] d in
            guard let s = self else { return }
            s.open(day: s.dayString(offset: 0, from: d))
        }
        calendarController = c
        c.show(over: window)
    }

    @objc func showPalette() { fileCache = nil; palette.show(over: window) }

    func title(for url: URL) -> String {
        let p = url.pathComponents.suffix(3).joined(separator: "-").replacingOccurrences(of: ".md", with: "")
        return Journal.date(p) != nil ? p : url.lastPathComponent
    }

    func buildMenu() {
        let main = NSMenu()
        func add(_ title: String, _ items: [(String, Selector, String)]) {
            let item = NSMenuItem(); main.addItem(item)
            let m = NSMenu(title: title); item.submenu = m
            for (t, sel, key) in items {
                if t == "-" { m.addItem(.separator()); continue }
                m.addItem(NSMenuItem(title: t, action: sel, keyEquivalent: key))
            }
        }
        add("Tiny Journal", [("Quit", #selector(NSApplication.terminate(_:)), "q")])
        add("File", [("Save", #selector(saveNow), "s"), ("Close", #selector(NSWindow.performClose(_:)), "w")])
        add("Edit", [
            ("Undo", Selector(("undo:")), "z"), ("Redo", Selector(("redo:")), "Z"), ("-", #selector(NSText.selectAll(_:)), ""),
            ("Cut", #selector(NSText.cut(_:)), "x"), ("Copy", #selector(NSText.copy(_:)), "c"),
            ("Paste", #selector(NSText.paste(_:)), "v"), ("Select All", #selector(NSText.selectAll(_:)), "a"),
        ])
        add("Go", [("Command Palette…", #selector(showPalette), "P"), ("Calendar", #selector(showCalendar), ""),
                    ("-", #selector(useDark), ""), ("Dark Mode", #selector(useDark), ""), ("Light Mode", #selector(useLight), ""), ("System Appearance", #selector(useSystem), "")])
        add("Todo", [("Toggle Checkbox", #selector(toggleCheckbox), "\r")])
        NSApp.mainMenu = main
    }

    // MARK: markdown highlighting
    static let baseFont = NSFont.monospacedSystemFont(ofSize: 14, weight: .regular)
    static let boldFont = NSFont.monospacedSystemFont(ofSize: 14, weight: .bold)
    static let italicFont = NSFontManager.shared.convert(baseFont, toHaveTrait: .italicFontMask)
    static let urlRe = try! NSRegularExpression(pattern: #"\b[a-z][a-z0-9+.-]*://[^\s<>"')\]]+"#, options: .caseInsensitive)
    static let mdLinkRe = try! NSRegularExpression(pattern: #"\[[^\]\n]+\]\(([^)\n]+)\)"#)

    /// The URL at a character index: a `[text](url)` link or a bare URL (trailing punctuation excluded).
    static func link(at index: Int, in text: String) -> URL? {
        let ns = text as NSString
        guard index >= 0, index < ns.length else { return nil }
        let line = ns.lineRange(for: NSRange(location: index, length: 0))
        for m in mdLinkRe.matches(in: text, range: line) where NSLocationInRange(index, m.range) {
            let target = ns.substring(with: m.range(at: 1)).trimmingCharacters(in: .whitespaces)
            if let u = URL(string: target), u.scheme != nil { return u }
        }
        for m in urlRe.matches(in: text, range: line) {
            var r = m.range
            while r.length > 0, ".,;:!?".contains(ns.substring(with: NSRange(location: NSMaxRange(r) - 1, length: 1))) { r.length -= 1 }
            if NSLocationInRange(index, r), let u = URL(string: ns.substring(with: r)) { return u }
        }
        return nil
    }

    static let rules: [(NSRegularExpression, [NSAttributedString.Key: Any])] = {
        func re(_ p: String, _ o: NSRegularExpression.Options = []) -> NSRegularExpression { try! NSRegularExpression(pattern: p, options: o) }
        return [
            (re(#"\*\*[^*\n]+\*\*|__[^_\n]+__"#), [.font: boldFont]),
            (re(#"(?<![*\w])\*[^*\s][^*\n]*\*(?!\*)|(?<![_\w])_[^_\s][^_\n]*_(?![_\w])"#), [.font: italicFont]),
            (re(#"~~[^~\n]+~~"#), [.strikethroughStyle: NSUnderlineStyle.single.rawValue, .foregroundColor: NSColor.secondaryLabelColor]),
            (urlRe, [.foregroundColor: NSColor.linkColor, .underlineStyle: NSUnderlineStyle.single.rawValue]),
            (re(#"\[[^\]\n]+\]\([^)\n]+\)"#), [.foregroundColor: NSColor.linkColor]),
            (re(#"`[^`\n]+`"#), [.foregroundColor: NSColor.systemOrange, .backgroundColor: NSColor.quaternaryLabelColor]),
            (re(#"^\s*([-*+]|\d+\.)(?= )"#, .anchorsMatchLines), [.foregroundColor: NSColor.systemBlue, .font: boldFont]),
            (re(#"^\s*(?:[-*+]|\d+\.) \[ \]"#, .anchorsMatchLines), [.foregroundColor: NSColor.systemRed]),
            (re(#"^\s*(?:[-*+]|\d+\.) \[[xX]\].*$"#, .anchorsMatchLines), [.foregroundColor: NSColor.secondaryLabelColor, .strikethroughStyle: NSUnderlineStyle.single.rawValue]),
            (re(#"^>.*$"#, .anchorsMatchLines), [.foregroundColor: NSColor.secondaryLabelColor, .font: italicFont]),
            (re(#"^#{1,6} .*$"#, .anchorsMatchLines), [.foregroundColor: NSColor.systemPurple, .font: NSFont.monospacedSystemFont(ofSize: 15, weight: .bold)]),
            (re(#"^(?:-{3,}|\*{3,}|_{3,})$"#, .anchorsMatchLines), [.foregroundColor: NSColor.tertiaryLabelColor]),
        ]
    }()

    func highlight() {
        if let ts = textView.textStorage { Editor.highlight(ts) }
    }

    /// Styles markdown in any text storage; the calendar preview shares it with the editor.
    static func highlight(_ ts: NSTextStorage) {
        let s = ts.string as NSString
        let full = NSRange(location: 0, length: s.length)
        ts.beginEditing()
        ts.setAttributes([.font: baseFont, .foregroundColor: NSColor.labelColor], range: full)
        // Fenced code blocks are styled as a unit and skipped by the inline rules.
        var code: [NSRange] = []
        var open: Int?
        s.enumerateSubstrings(in: full, options: .byLines) { line, r, enc, _ in
            guard let line = line else { return }
            if line.trimmingCharacters(in: .whitespaces).hasPrefix("```") {
                if let o = open { code.append(NSRange(location: o, length: NSMaxRange(enc) - o)); open = nil } else { open = r.location }
            }
        }
        if let o = open { code.append(NSRange(location: o, length: s.length - o)) }
        for (re, attrs) in rules {
            re.enumerateMatches(in: ts.string, range: full) { m, _, _ in
                guard let r = m?.range, !code.contains(where: { NSIntersectionRange($0, r).length > 0 }) else { return }
                ts.addAttributes(attrs, range: r)
            }
        }
        for r in code { ts.setAttributes([.font: baseFont, .foregroundColor: NSColor.systemOrange], range: r) }
        ts.endEditing()
    }

    // MARK: saving
    func textDidChange(_ n: Notification) {
        highlight()
        dirty = true
        saveTimer?.invalidate()
        saveTimer = Timer.scheduledTimer(withTimeInterval: 0.5, repeats: false) { [weak self] _ in self?.saveNow() }
    }

    @objc func saveNow() {
        guard dirty else { return }
        do {
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try textView.string.write(to: url, atomically: true, encoding: .utf8)
            dirty = false
        } catch { NSSound.beep() }
    }

    func windowDidResignKey(_ n: Notification) { saveNow() }
    func applicationDidResignActive(_ n: Notification) { saveNow() }
    func windowWillClose(_ n: Notification) { saveNow(); NSApp.terminate(nil) }
    func applicationWillTerminate(_ n: Notification) { saveNow() }
    /// Opening the app again (Finder, Dock, launcher) shows today's note, as a fresh launch would.
    func applicationShouldHandleReopen(_ s: NSApplication, hasVisibleWindows: Bool) -> Bool {
        calendarController?.panel.close()
        palette?.panel.close()
        open(day: journal.day(offset: 0))
        if window?.isMiniaturized == true { window.deminiaturize(nil) }
        window?.makeKeyAndOrderFront(nil)
        return false
    }
    func applicationShouldTerminateAfterLastWindowClosed(_ s: NSApplication) -> Bool { true }

    // MARK: markdown list behaviour
    static let listRe = try! NSRegularExpression(pattern: #"^(\s*)([-*+]|\d+\.)( \[[ xX]\])?( +)(.*)$"#)

    func currentLine() -> (range: NSRange, text: String) {
        let s = textView.string as NSString
        let r = s.lineRange(for: NSRange(location: textView.selectedRange().location, length: 0))
        var text = s.substring(with: r)
        if text.hasSuffix("\n") { text.removeLast() }
        return (NSRange(location: r.location, length: (text as NSString).length), text)
    }

    func textView(_ tv: NSTextView, doCommandBy sel: Selector) -> Bool {
        guard sel == #selector(NSResponder.insertNewline(_:)) else { return false }
        let sr = tv.selectedRange()
        let (lr, line) = currentLine()
        guard sr.length == 0, sr.location == lr.location + lr.length else { return false } // only at end of line
        let ns = line as NSString
        guard let m = Editor.listRe.firstMatch(in: line, range: NSRange(location: 0, length: ns.length)) else { return false }
        let indent = ns.substring(with: m.range(at: 1))
        var marker = ns.substring(with: m.range(at: 2))
        let hasBox = m.range(at: 3).location != NSNotFound
        let content = ns.substring(with: m.range(at: 5))

        if content.trimmingCharacters(in: .whitespaces).isEmpty {
            // Empty item: end the list (remove the marker).
            tv.insertText("", replacementRange: lr)
            return true
        }
        if marker.hasSuffix("."), let n = Int(marker.dropLast()) { marker = "\(n + 1)." }
        tv.insertText("\n" + indent + marker + (hasBox ? " [ ]" : "") + " ", replacementRange: sr)
        return true
    }

    @objc func toggleCheckbox() {
        let (lr, line) = currentLine()
        let ns = line as NSString
        var out: String
        if let m = Editor.listRe.firstMatch(in: line, range: NSRange(location: 0, length: ns.length)) {
            let indent = ns.substring(with: m.range(at: 1)), marker = ns.substring(with: m.range(at: 2))
            let content = ns.substring(with: m.range(at: 5))
            if m.range(at: 3).location != NSNotFound {
                let done = ns.substring(with: m.range(at: 3)).lowercased().contains("x")
                out = "\(indent)\(marker) [\(done ? " " : "x")] \(content)"
            } else {
                out = "\(indent)\(marker) [ ] \(content)"
            }
        } else {
            let trimmed = line.drop(while: { $0 == " " || $0 == "\t" })
            let indent = String(line.prefix(line.count - trimmed.count))
            out = "\(indent)- [ ] \(trimmed)"
        }
        let caret = textView.selectedRange().location
        let col = caret - lr.location
        textView.insertText(out, replacementRange: lr)
        let newCol = min(max(col + (out.count - line.count), 0), out.count)
        textView.setSelectedRange(NSRange(location: lr.location + newCol, length: 0))
    }
}
