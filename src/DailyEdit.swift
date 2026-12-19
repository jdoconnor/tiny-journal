// daily-edit: a tiny markdown note editor with VS Code-style list continuation.
// Build: swiftc -O -o bin/daily-edit src/DailyEdit.swift -framework Cocoa
import Cocoa

final class Editor: NSObject, NSApplicationDelegate, NSWindowDelegate, NSTextViewDelegate {
    let url: URL
    var window: NSWindow!
    var textView: NSTextView!
    var saveTimer: Timer?
    var dirty = false

    init(url: URL) { self.url = url }

    // MARK: setup
    func applicationDidFinishLaunching(_ n: Notification) {
        buildMenu()
        let scroll = NSScrollView(frame: NSRect(x: 0, y: 0, width: 640, height: 720))
        scroll.hasVerticalScroller = true
        scroll.autohidesScrollers = true
        scroll.drawsBackground = false

        let tv = NSTextView(frame: scroll.bounds)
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

        tv.string = (try? String(contentsOf: url, encoding: .utf8)) ?? ""
        tv.undoManager?.removeAllActions()
        // Cursor at end of the file, ready to type.
        tv.setSelectedRange(NSRange(location: (tv.string as NSString).length, length: 0))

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
    }

    func title(for url: URL) -> String {
        let p = url.pathComponents.suffix(3)
        return p.count == 3 ? p.joined(separator: "-").replacingOccurrences(of: ".md", with: "") : url.lastPathComponent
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
        add("daily-edit", [("Quit", #selector(NSApplication.terminate(_:)), "q")])
        add("File", [("Save", #selector(saveNow), "s"), ("Close", #selector(NSWindow.performClose(_:)), "w")])
        add("Edit", [
            ("Undo", Selector(("undo:")), "z"), ("Redo", Selector(("redo:")), "Z"), ("-", #selector(NSText.selectAll(_:)), ""),
            ("Cut", #selector(NSText.cut(_:)), "x"), ("Copy", #selector(NSText.copy(_:)), "c"),
            ("Paste", #selector(NSText.paste(_:)), "v"), ("Select All", #selector(NSText.selectAll(_:)), "a"),
        ])
        add("Todo", [("Toggle Checkbox", #selector(toggleCheckbox), "\r")])
        NSApp.mainMenu = main
    }

    // MARK: saving
    func textDidChange(_ n: Notification) {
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

    func windowWillClose(_ n: Notification) { saveNow(); NSApp.terminate(nil) }
    func applicationWillTerminate(_ n: Notification) { saveNow() }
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

// MARK: main
guard CommandLine.arguments.count > 1 else {
    FileHandle.standardError.write("usage: daily-edit <file.md>\n".data(using: .utf8)!)
    exit(2)
}
let path = (CommandLine.arguments[1] as NSString).expandingTildeInPath
let app = NSApplication.shared
let editor = Editor(url: URL(fileURLWithPath: path))
app.setActivationPolicy(.regular)
app.delegate = editor
app.run()
