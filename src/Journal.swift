// Command line parsing and daily note creation. Notes live at <root>/<yyyy>/<mm>/<dd>.md.
import Foundation

struct CLIError: Error {
    let message: String
    let status: Int32
    init(_ message: String, status: Int32 = 2) { self.message = message; self.status = status }
}

let usage = """
daily - edit today's journal note, or any file

Usage:
  daily                      open today's note (creating it from the template)
  daily <file>               edit that file
  daily -1 | +1              yesterday / tomorrow (any signed offset)
  daily --today | --yesterday | --tomorrow
  daily --date YYYY-MM-DD    a specific day's note
  daily --offset N           the note N days from today
  daily --calendar           open with the calendar view showing
  daily --dark | --light | --system    appearance (remembered)
  daily --path ...           print the path only (no editor)
  daily -- <file>            edit a file whose name starts with - or +

Env:
  DAILY_DIR       notes root      (default: ~/Journal)
  DAILY_TEMPLATE  template file   (default: ~/.config/daily/template.md, then the bundled one)
  DAILY_EDITOR    editor command  (default: the built-in editor)
"""

struct Options: Equatable {
    enum Target: Equatable { case day(offset: Int), date(String), file(String) }
    var target = Target.day(offset: 0)
    var pathOnly = false
    var calendar = false
    var appearance = ""
    var help = false

    static func parse(_ args: [String]) throws -> Options {
        var o = Options()
        var file: String?
        var dayGiven = false, flagsDone = false
        var rest = args[...]
        func value(_ flag: String) throws -> String {
            guard let v = rest.popFirst() else { throw CLIError("\(flag) needs a value") }
            return v
        }
        func setDay(_ t: Target) { o.target = t; dayGiven = true }
        func setFile(_ f: String) throws {
            guard file == nil else { throw CLIError("only one file can be opened at a time") }
            file = f
        }
        while let a = rest.popFirst() {
            if flagsDone { try setFile(a); continue }
            switch a {
            case "--": flagsDone = true
            case "-h", "--help": o.help = true
            case "--path": o.pathOnly = true
            case "--calendar": o.calendar = true
            case "--dark", "--light", "--system": o.appearance = String(a.dropFirst(2))
            case "--today": setDay(.day(offset: 0))
            case "--yesterday": setDay(.day(offset: -1))
            case "--tomorrow": setDay(.day(offset: 1))
            case "--date":
                let v = try value(a)
                guard Journal.date(v) != nil else { throw CLIError("bad date '\(v)' (use YYYY-MM-DD)") }
                setDay(.date(v))
            case "--offset":
                let v = try value(a)
                guard let n = Int(v) else { throw CLIError("bad offset '\(v)'") }
                setDay(.day(offset: n))
            default:
                if a.range(of: #"^[+-]\d+$"#, options: .regularExpression) != nil, let n = Int(a) { setDay(.day(offset: n)) }
                else if a.hasPrefix("--") { throw CLIError("unknown option '\(a)'") }
                else { try setFile(a) }
            }
        }
        if let f = file {
            guard !dayGiven else { throw CLIError("give either a file or a day, not both") }
            o.target = .file(f)
        }
        return o
    }
}

struct Journal {
    var env = ProcessInfo.processInfo.environment

    static let dayFmt = formatter("yyyy-MM-dd")
    static func formatter(_ format: String) -> DateFormatter {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = format
        return f
    }
    /// Strict YYYY-MM-DD: rejects impossible days such as 2026-02-30.
    static func date(_ s: String) -> Date? {
        guard s.range(of: #"^\d{4}-\d{2}-\d{2}$"#, options: .regularExpression) != nil else { return nil }
        return dayFmt.date(from: s)
    }

    var home: String { env["HOME"] ?? NSHomeDirectory() }
    private func setting(_ key: String) -> String? { env[key].flatMap { $0.isEmpty ? nil : $0 } }

    var root: URL {
        let dir = setting("DAILY_DIR") ?? home + "/Journal"
        return URL(fileURLWithPath: (dir as NSString).expandingTildeInPath).standardizedFileURL
    }

    func day(offset: Int, from base: Date = Date()) -> String {
        Journal.dayFmt.string(from: Calendar.current.date(byAdding: .day, value: offset, to: base) ?? base)
    }

    private func relativePath(_ day: String) -> String {
        day.replacingOccurrences(of: "-", with: "/") + ".md"
    }

    /// Path of the note for `day` (YYYY-MM-DD), creating it from the template if it does not exist.
    func note(day: String) throws -> URL {
        guard let date = Journal.date(day) else { throw CLIError("bad date '\(day)'") }
        let file = root.appendingPathComponent(relativePath(day))
        let fm = FileManager.default
        if fm.fileExists(atPath: file.path) { return file }

        let template = try templateText()
        let carry = template.contains("{{carryover}}") ? carryover(before: relativePath(day)) : []
        var lines = template.components(separatedBy: "\n")
        if lines.last == "" { lines.removeLast() }
        let out = lines.flatMap { line -> [String] in
            if line.contains("{{carryover}}") { return carry }
            return [line.replacingOccurrences(of: "{{date}}", with: day)
                .replacingOccurrences(of: "{{weekday}}", with: Journal.formatter("EEEE").string(from: date))
                .replacingOccurrences(of: "{{pretty}}", with: Journal.formatter("EEEE, MMMM d, yyyy").string(from: date))]
        }
        do {
            try fm.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
            try (out.joined(separator: "\n") + "\n").write(to: file, atomically: true, encoding: .utf8)
        } catch { throw CLIError("cannot create \(file.path): \(error.localizedDescription)", status: 1) }
        return file
    }

    /// DAILY_TEMPLATE, else the user's template, else template.md beside the bin/ folder.
    private func templateText() throws -> String {
        let user = home + "/.config/daily/template.md"
        let exe = URL(fileURLWithPath: Bundle.main.executablePath ?? CommandLine.arguments[0]).resolvingSymlinksInPath()
        // In the app: Contents/Resources. In a checkout: beside the bin/ folder.
        let up = exe.deletingLastPathComponent().deletingLastPathComponent()
        let inApp = up.appendingPathComponent("Resources/template.md").path
        let bundled = FileManager.default.fileExists(atPath: inApp) ? inApp : up.appendingPathComponent("template.md").path
        let path = setting("DAILY_TEMPLATE") ?? (FileManager.default.fileExists(atPath: user) ? user : bundled)
        guard let text = try? String(contentsOfFile: path, encoding: .utf8) else {
            throw CLIError("template not found: \(path)", status: 1)
        }
        return text
    }

    /// Unchecked todos from the most recent note earlier than `rel` (yyyy/mm/dd.md).
    private func carryover(before rel: String) -> [String] {
        guard let all = FileManager.default.enumerator(atPath: root.path) else { return [] }
        var previous = ""
        for case let p as String in all
        where p > previous && p < rel && p.range(of: #"^\d{4}/\d{2}/\d{2}\.md$"#, options: .regularExpression) != nil {
            previous = p
        }
        guard !previous.isEmpty,
              let text = try? String(contentsOf: root.appendingPathComponent(previous), encoding: .utf8) else { return [] }
        return text.components(separatedBy: "\n")
            .filter { $0.range(of: #"^\s*[-*] \[ \] \S"#, options: .regularExpression) != nil }
    }

    /// The file the parsed options refer to.
    func resolve(_ target: Options.Target) throws -> URL {
        switch target {
        case .day(let offset): return try note(day: day(offset: offset))
        case .date(let d): return try note(day: d)
        case .file(let f):
            // Follow symlinks so saving (which replaces the file) does not replace the link.
            let url = URL(fileURLWithPath: (f as NSString).expandingTildeInPath).standardizedFileURL.resolvingSymlinksInPath()
            var isDir: ObjCBool = false
            if FileManager.default.fileExists(atPath: url.path, isDirectory: &isDir) {
                if isDir.boolValue { throw CLIError("\(f) is a directory", status: 1) }
                // Anything unreadable as text would show as empty, and typing would then overwrite it.
                if (try? String(contentsOf: url, encoding: .utf8)) == nil { throw CLIError("\(f) is not a readable UTF-8 text file", status: 1) }
            }
            return url
        }
    }
}
