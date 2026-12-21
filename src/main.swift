// Entry point; kept apart from the editor so tests can compile it without launching.
import Cocoa

func fail(_ message: String, _ status: Int32) -> Never {
    FileHandle.standardError.write("daily: \(message)\n".data(using: .utf8)!)
    exit(status)
}

let options: Options
let file: URL
do {
    options = try Options.parse(Array(CommandLine.arguments.dropFirst()))
    if options.help { print(usage); exit(0) }
    file = try Journal().resolve(options.target)
} catch let e as CLIError {
    fail(e.message, e.status)
}

// `daily 2026-12-25` used to open that day's note; say so rather than silently editing a new file.
if case .file(let name) = options.target, Journal.date(name) != nil, !FileManager.default.fileExists(atPath: file.path) {
    FileHandle.standardError.write("daily: editing a new file named \(name); for that day's note use --date \(name)\n".data(using: .utf8)!)
}

if options.pathOnly { print(file.path); exit(0) }

if let command = ProcessInfo.processInfo.environment["DAILY_EDITOR"], !command.isEmpty {
    // Through the shell so values with arguments ("code -w") work.
    let argv = ["/bin/sh", "-c", command + " \"$1\"", "sh", file.path].map { strdup($0) } + [nil]
    execv("/bin/sh", argv)
    fail("cannot run \(command)", 1)
}

// One editor at a time: hold a lock for our lifetime; if it is taken, forward the file to the running editor.
let lockPath = NSTemporaryDirectory() + "tiny-journal.lock"
let lockFd = open(lockPath, O_CREAT | O_RDWR, 0o600)
if lockFd >= 0, flock(lockFd, LOCK_EX | LOCK_NB) != 0 {
    DistributedNotificationCenter.default().postNotificationName(
        Editor.handoffName, object: nil,
        userInfo: ["path": file.path, "calendar": options.calendar ? "1" : "", "appearance": options.appearance],
        deliverImmediately: true)
    Thread.sleep(forTimeInterval: 0.3)   // let the notification leave before we exit
    exit(0)
}
let app = NSApplication.shared
let editor = Editor(url: file, showCalendarOnLaunch: options.calendar, appearance: options.appearance)
app.setActivationPolicy(.regular)
app.delegate = editor
app.run()
