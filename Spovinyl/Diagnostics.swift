import Darwin
import Foundation

/// Keeps a short log of the last steps, so a problem on a real device can be found.
/// The log is a small file in Application Support. It holds only step names and
/// the name and reason of an uncaught exception, or a system signal number.
enum Diagnostics {
    private static let noteKey = "spovinyl.lastRunNote.v1"
    private static let fileName = "diagnostics.log"
    private static var fd: Int32 = -1
    private static var started = false
    private static var frames = [UnsafeMutableRawPointer?](repeating: nil, count: 40)

    private static let fileURL: URL = {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSTemporaryDirectory(), isDirectory: true)
        let folder = base.appendingPathComponent("Spovinyl", isDirectory: true)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder.appendingPathComponent(fileName)
    }()

    /// Starts a fresh log for this run. It first saves a note if the last run
    /// stopped before it closed (an exception, a signal, or a step with no close).
    static func start() {
        guard !started else { return }
        started = true
        saveNoteFromLastRun()
        fd = open(fileURL.path, O_WRONLY | O_CREAT | O_TRUNC, S_IRUSR | S_IWUSR)
        write("START\n")
        NSSetUncaughtExceptionHandler { exception in
            Diagnostics.write("EXCEPTION \(exception.name.rawValue): \(exception.reason ?? "no reason")\n")
        }
        for sig in [SIGABRT, SIGSEGV, SIGBUS, SIGILL, SIGTRAP, SIGFPE] {
            signal(sig, spovinylSignalHandler)
        }
    }

    /// Notes a step before the app calls into the music service.
    static func step(_ name: String) {
        write("STEP \(name)\n")
    }

    /// Marks a normal close of the screen so the run is not taken for a crash.
    static func markClosed() {
        write("PAUSE\n")
    }

    /// The note from the last run, if there is one.
    static func note() -> String? {
        UserDefaults.standard.string(forKey: noteKey)
    }

    static func clearNote() {
        UserDefaults.standard.removeObject(forKey: noteKey)
    }

    fileprivate static func write(_ text: String) {
        guard fd >= 0 else { return }
        text.withCString { pointer in
            _ = Darwin.write(fd, pointer, strlen(pointer))
        }
    }

    /// Writes the current call stack to the log. Used only in the signal handler.
    fileprivate static func writeStack() {
        guard fd >= 0 else { return }
        let count = backtrace(&frames, Int32(frames.count))
        guard count > 0 else { return }
        backtrace_symbols_fd(&frames, count, fd)
    }

    private static func saveNoteFromLastRun() {
        guard let text = try? String(contentsOf: fileURL, encoding: .utf8) else { return }
        let lines = text.split(separator: "\n").map(String.init).filter { !$0.isEmpty }
        guard let start = lines.lastIndex(of: "START") else { return }
        let run = Array(lines[(start + 1)...])
        guard let last = run.last, last != "PAUSE" else { return }

        if let crash = run.last(where: { $0.hasPrefix("EXCEPTION ") || $0.hasPrefix("SIGNAL ") }) {
            let steps = run.prefix(while: { $0 != crash })
                .filter { $0.hasPrefix("STEP ") }
                .suffix(6)
                .map { String($0.dropFirst(5)) }
            var detail: String
            var stackLines: [String] = []
            if crash.hasPrefix("EXCEPTION ") {
                detail = String(crash.dropFirst("EXCEPTION ".count))
            } else if let number = crash.split(separator: " ").last, let sig = Int32(String(number)) {
                detail = "Stopped by system signal \(sig)."
                if let crashIndex = run.lastIndex(of: crash) {
                    let afterCrash = run[(crashIndex + 1)...].prefix { line in
                        !line.hasPrefix("STEP ") && !line.hasPrefix("SIGNAL ")
                            && !line.hasPrefix("EXCEPTION ") && line != "START" && line != "PAUSE"
                    }
                    stackLines = afterCrash
                        .map { $0.trimmingCharacters(in: .whitespaces) }
                        .filter { !$0.isEmpty }
                        .prefix(10)
                        .map { String($0) }
                }
            } else {
                detail = "Stopped by a system signal."
            }
            var lines = [detail]
            if !stackLines.isEmpty {
                lines.append("Stack:\n" + stackLines.joined(separator: "\n"))
            }
            if !steps.isEmpty {
                lines.append("Steps: \(steps.joined(separator: " > "))")
            }
            UserDefaults.standard.set(lines.joined(separator: " "), forKey: noteKey)
            return
        }

        // No exception or signal was written. The system may have ended the app
        // while the main thread waited (watchdog), or the user closed it.
        let steps = run.filter { $0.hasPrefix("STEP ") }.suffix(6).map { String($0.dropFirst(5)) }
        if !steps.isEmpty {
            UserDefaults.standard.set("App stopped after: \(steps.joined(separator: " > "))", forKey: noteKey)
        }
    }
}

private func spovinylSignalHandler(_ signalNumber: Int32) {
    Diagnostics.write("SIGNAL \(signalNumber)\n")
    Diagnostics.writeStack()
    signal(signalNumber, SIG_DFL)
    raise(signalNumber)
}
