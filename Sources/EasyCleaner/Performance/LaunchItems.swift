import AppKit
import Darwin
import Foundation

/// Background item backed by a launchd plist (PerformanceService.LaunchAgentModel).
struct LaunchItem: Identifiable, Hashable {
    enum Domain: String, CaseIterable {
        case userAgent = "~/Library/LaunchAgents"
        case globalAgent = "/Library/LaunchAgents"
        case globalDaemon = "/Library/LaunchDaemons"

        var title: String {
            switch self {
            case .userAgent: "User Launch Agents"
            case .globalAgent: "System Launch Agents"
            case .globalDaemon: "Launch Daemons"
            }
        }

        var needsAdmin: Bool { self != .userAgent }
    }

    let plist: URL
    let label: String
    let program: String?
    let domain: Domain
    let isBroken: Bool
    var isLoaded = false

    var id: URL { plist }

    /// App bundle that owns the executable, used for a friendly name/icon.
    var ownerApp: URL? {
        guard let program, let range = program.range(of: ".app/") else { return nil }
        return URL(fileURLWithPath: String(program[..<range.lowerBound]) + ".app")
    }
}

enum LaunchItemsScanner {
    static func scan(domains: [LaunchItem.Domain] = LaunchItem.Domain.allCases) -> [LaunchItem] {
        let loaded = loadedUserLabels()
        return domains.flatMap { domain in
            FS.children(domain.rawValue).compactMap { url -> LaunchItem? in
                guard url.pathExtension == "plist",
                      let dict = NSDictionary(contentsOf: url) as? [String: Any] else { return nil }
                let label = dict["Label"] as? String ?? url.deletingPathExtension().lastPathComponent
                let program = dict["Program"] as? String ?? (dict["ProgramArguments"] as? [String])?.first
                // BundleProgram-based items are resolved relative to their app and are never "broken" here.
                let broken = program.map { $0.hasPrefix("/") && !FS.fm.fileExists(atPath: $0) } ?? false
                var item = LaunchItem(plist: url, label: label, program: program, domain: domain, isBroken: broken)
                item.isLoaded = loaded.contains(label)
                return item
            }
        }
        .sorted { $0.label.localizedCaseInsensitiveCompare($1.label) == .orderedAscending }
    }

    private static func loadedUserLabels() -> Set<String> {
        let out = Shell.run("/bin/launchctl", ["list"]).output
        return Set(out.split(separator: "\n").dropFirst().compactMap { line in
            line.split(separator: "\t").last.map(String.init)
        })
    }

    /// Unloads and moves the plists to the Trash. Global items need one administrator prompt.
    @MainActor
    static func remove(_ items: [LaunchItem]) async -> Remover.Outcome {
        var outcome = Remover.Outcome()
        let uid = getuid()
        let user = items.filter { !$0.domain.needsAdmin }
        for item in user {
            Shell.run("/bin/launchctl", ["bootout", "gui/\(uid)", item.plist.path])
        }
        let trashed = await Remover.moveToTrash(user.map(\.plist))
        outcome.removed += trashed.removed
        outcome.failed += trashed.failed

        let global = items.filter(\.domain.needsAdmin)
        if !global.isEmpty {
            let trash = FS.home.appendingPathComponent(".Trash").path
            let script = global.map { item in
                let domain = item.domain == .globalDaemon ? "system" : "gui/\(uid)"
                return "/bin/launchctl bootout \(domain) \(Shell.quote(item.plist.path)) 2>/dev/null; "
                    + "/bin/mv -f \(Shell.quote(item.plist.path)) \(Shell.quote(trash))/"
            }.joined(separator: "; ")
            _ = await Task.detached { Shell.runAsAdmin(script) }.value
            for item in global {
                if FS.exists(item.plist) { outcome.failed.append(item.plist) } else { outcome.removed.append(item.plist) }
            }
        }
        return outcome
    }
}

/// Login items registered with System Events (LaunchServicesLoginItemModel).
struct LoginItem: Identifiable, Hashable {
    let name: String
    let path: String
    var id: String { name + path }
    var url: URL { URL(fileURLWithPath: path) }
}

enum LoginItemsService {
    static func fetch() -> [LoginItem] {
        let script = """
        set out to ""
        tell application "System Events"
            repeat with li in login items
                set out to out & (name of li) & tab & (path of li) & linefeed
            end repeat
        end tell
        return out
        """
        return Shell.appleScript(script).output.split(separator: "\n").compactMap { line in
            let parts = line.split(separator: "\t", maxSplits: 1).map(String.init)
            guard parts.count == 2 else { return nil }
            return LoginItem(name: parts[0], path: parts[1])
        }
    }

    static func remove(_ item: LoginItem) -> Bool {
        Shell.appleScript("tell application \"System Events\" to delete login item \"\(Shell.escape(item.name))\"").ok
    }
}
