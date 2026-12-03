import AppKit
import Foundation

enum Fmt {
    static func bytes(_ value: Int64) -> String {
        ByteCountFormatter.string(fromByteCount: value, countStyle: .file)
    }

    static let date: DateFormatter = {
        let f = DateFormatter()
        f.dateStyle = .medium
        f.timeStyle = .none
        return f
    }()

    /// "1 item", "8,353 items"; pass `plural` when it isn't the singular plus "s".
    static func count(_ n: Int, _ singular: String, _ plural: String? = nil) -> String {
        "\(n.formatted()) \(n == 1 ? singular : plural ?? singular + "s")"
    }

    /// "today at 10:42", "yesterday at 09:15" or "Oct 3 at 18:00".
    static func moment(_ date: Date) -> String {
        let time = date.formatted(date: .omitted, time: .shortened)
        if Calendar.current.isDateInToday(date) { return "today at \(time)" }
        if Calendar.current.isDateInYesterday(date) { return "yesterday at \(time)" }
        return "\(date.formatted(.dateTime.month(.abbreviated).day())) at \(time)"
    }

    /// "Today", "Yesterday", "3 days ago", "8 months ago".
    static func relativeDay(_ date: Date?) -> String {
        guard let date else { return "Unknown" }
        if Calendar.current.isDateInToday(date) { return "Today" }
        if Calendar.current.isDateInYesterday(date) { return "Yesterday" }
        return relative.localizedString(for: date, relativeTo: .now)
    }

    private static let relative: RelativeDateTimeFormatter = {
        let f = RelativeDateTimeFormatter()
        f.unitsStyle = .full
        return f
    }()

    /// "under a second", "3 s", "2 min 5 s".
    static func duration(_ seconds: TimeInterval) -> String {
        guard seconds >= 1 else { return "under a second" }
        let total = Int(seconds.rounded())
        return total < 60 ? "\(total) s" : "\(total / 60) min \(total % 60) s"
    }
}

enum FS {
    static let fm = FileManager.default
    static let home = fm.homeDirectoryForCurrentUser

    static func url(_ path: String) -> URL {
        URL(fileURLWithPath: (path as NSString).expandingTildeInPath)
    }

    static func exists(_ url: URL) -> Bool {
        fm.fileExists(atPath: url.path)
    }

    static func isDirectory(_ url: URL) -> Bool {
        var dir: ObjCBool = false
        return fm.fileExists(atPath: url.path, isDirectory: &dir) && dir.boolValue
    }

    /// Direct children, skipping `.DS_Store`.
    static func children(_ url: URL) -> [URL] {
        let items = (try? fm.contentsOfDirectory(at: url, includingPropertiesForKeys: nil, options: [])) ?? []
        return items.filter { $0.lastPathComponent != ".DS_Store" }
    }

    static func children(_ path: String, excluding: Set<String> = []) -> [URL] {
        children(url(path)).filter { !excluding.contains($0.lastPathComponent) }
    }

    static func existing(_ paths: [String]) -> [URL] {
        paths.map(url).filter(exists)
    }

    private static let sizeKeys: Set<URLResourceKey> = [
        .isRegularFileKey, .isDirectoryKey, .isSymbolicLinkKey,
        .totalFileAllocatedSizeKey, .fileAllocatedSizeKey,
    ]

    /// On-disk (allocated) size of a file or a whole directory tree. Symlinks count as 0.
    static func allocatedSize(_ url: URL) -> Int64 {
        guard let values = try? url.resourceValues(forKeys: sizeKeys) else { return 0 }
        if values.isSymbolicLink == true { return 0 }
        if values.isDirectory != true {
            return Int64(values.totalFileAllocatedSize ?? values.fileAllocatedSize ?? 0)
        }
        guard let walker = fm.enumerator(
            at: url, includingPropertiesForKeys: Array(sizeKeys), options: [],
            errorHandler: { _, _ in true }
        ) else { return 0 }
        var total: Int64 = 0
        for case let file as URL in walker {
            guard let v = try? file.resourceValues(forKeys: sizeKeys), v.isRegularFile == true else { continue }
            total += Int64(v.totalFileAllocatedSize ?? v.fileAllocatedSize ?? 0)
        }
        return total
    }

    static func modificationDate(_ url: URL) -> Date? {
        (try? url.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate
    }

    static func reveal(_ url: URL) {
        NSWorkspace.shared.activateFileViewerSelecting([url])
    }
}

struct ShellResult {
    let status: Int32
    let output: String
    let error: String
    var ok: Bool { status == 0 }
}

enum Shell {
    @discardableResult
    static func run(_ launchPath: String, _ arguments: [String]) -> ShellResult {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: launchPath)
        process.arguments = arguments
        let out = Pipe(), err = Pipe()
        process.standardOutput = out
        process.standardError = err
        do { try process.run() } catch {
            return ShellResult(status: -1, output: "", error: error.localizedDescription)
        }
        let outData = out.fileHandleForReading.readDataToEndOfFile()
        let errData = err.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        return ShellResult(
            status: process.terminationStatus,
            output: String(decoding: outData, as: UTF8.self),
            error: String(decoding: errData, as: UTF8.self)
        )
    }

    static func appleScript(_ source: String) -> ShellResult {
        run("/usr/bin/osascript", ["-e", source])
    }

    /// Runs a shell command as root after the standard macOS administrator prompt.
    static func runAsAdmin(_ command: String) -> ShellResult {
        appleScript("do shell script \"\(escape(command))\" with administrator privileges")
    }

    static func escape(_ s: String) -> String {
        s.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\"")
    }

    /// Single-quotes a path for /bin/sh.
    static func quote(_ s: String) -> String {
        "'" + s.replacingOccurrences(of: "'", with: "'\\''") + "'"
    }
}

enum Remover {
    struct Outcome {
        var removed: [URL] = []
        var failed: [URL] = []
    }

    /// Moves items to the Trash (recoverable), like Finder does.
    @MainActor
    static func moveToTrash(_ urls: [URL]) async -> Outcome {
        guard !urls.isEmpty else { return Outcome() }
        let moved: [URL: URL] = await withCheckedContinuation { cont in
            NSWorkspace.shared.recycle(urls) { map, _ in cont.resume(returning: map) }
        }
        var outcome = Outcome()
        for url in urls {
            if moved[url] != nil || (try? FS.fm.trashItem(at: url, resultingItemURL: nil)) != nil {
                outcome.removed.append(url)
            } else {
                outcome.failed.append(url)
            }
        }
        return outcome
    }
}

enum Permissions {
    /// TCC-protected file that is only readable with Full Disk Access.
    static var hasFullDiskAccess: Bool {
        let probes = [
            "/Library/Application Support/com.apple.TCC/TCC.db",
            FS.home.appendingPathComponent("Library/Safari/Bookmarks.plist").path,
        ]
        return probes.contains { FileHandle(forReadingAtPath: $0) != nil }
    }

    static func openFullDiskAccessSettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_AllFiles") {
            NSWorkspace.shared.open(url)
        }
    }
}

/// Thread-safe counter used to report progress from background scans.
final class AtomicCounter: @unchecked Sendable {
    private let lock = NSLock()
    private var value = 0
    func add(_ n: Int = 1) { lock.lock(); value += n; lock.unlock() }
    var current: Int { lock.lock(); defer { lock.unlock() }; return value }
}
