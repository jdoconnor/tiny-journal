// Entry point; kept apart from DailyEdit.swift so tests can compile the editor without launching it.
import Cocoa

// MARK: main
guard CommandLine.arguments.count > 1 else {
    FileHandle.standardError.write("usage: daily-edit <file.md>\n".data(using: .utf8)!)
    exit(2)
}
let path = (CommandLine.arguments[1] as NSString).expandingTildeInPath
// One editor at a time: hold a lock for our lifetime; if it is taken, forward the file to the running editor.
let lockPath = NSTemporaryDirectory() + "tiny-journal.lock"
let lockFd = open(lockPath, O_CREAT | O_RDWR, 0o600)
if lockFd >= 0, flock(lockFd, LOCK_EX | LOCK_NB) != 0 {
    DistributedNotificationCenter.default().postNotificationName(
        Editor.handoffName, object: nil,
        userInfo: ["path": path, "calendar": ProcessInfo.processInfo.environment["DAILY_CALENDAR"] ?? "",
                   "appearance": ProcessInfo.processInfo.environment["DAILY_APPEARANCE"] ?? ""],
        deliverImmediately: true)
    Thread.sleep(forTimeInterval: 0.3)   // let the notification leave before we exit
    exit(0)
}
let app = NSApplication.shared
let editor = Editor(url: URL(fileURLWithPath: path))
app.setActivationPolicy(.regular)
app.delegate = editor
app.run()
