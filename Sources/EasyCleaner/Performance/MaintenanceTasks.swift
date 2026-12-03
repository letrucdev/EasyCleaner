import AppKit
import Darwin
import Foundation

/// Maintenance tasks from PerformanceService (`*TaskRunner`). Privileged tasks are batched
/// into one administrator prompt via AppleScript.
enum MaintenanceTask: String, CaseIterable, Identifiable {
    case freeUpRAM, thinSnapshots, flushDNS, reindexSpotlight, periodicScripts, speedUpMail, repairPermissions

    var id: String { rawValue }

    var title: String {
        switch self {
        case .freeUpRAM: "Free Up RAM"
        case .thinSnapshots: "Thin Time Machine Snapshots"
        case .flushDNS: "Flush DNS Cache"
        case .reindexSpotlight: "Reindex Spotlight"
        case .periodicScripts: "Run Periodic Scripts"
        case .speedUpMail: "Speed Up Mail"
        case .repairPermissions: "Repair Disk Permissions"
        }
    }

    var detail: String {
        switch self {
        case .freeUpRAM: "Clears inactive memory so apps can use it."
        case .thinSnapshots: "Removes local snapshots to reclaim purgeable space."
        case .flushDNS: "Fixes websites that stop loading after a network change."
        case .reindexSpotlight: "Rebuilds the search index when results go missing. Can take an hour."
        case .periodicScripts: "Runs the daily, weekly and monthly maintenance scripts."
        case .speedUpMail: "Compacts the Mail database. Quit Mail before running."
        case .repairPermissions: "Resets permissions on your home folder."
        }
    }

    var icon: String {
        switch self {
        case .freeUpRAM: "memorychip"
        case .thinSnapshots: "clock.arrow.circlepath"
        case .flushDNS: "network"
        case .reindexSpotlight: "magnifyingglass"
        case .periodicScripts: "calendar.badge.clock"
        case .speedUpMail: "envelope"
        case .repairPermissions: "lock.rotation"
        }
    }

    /// Part of the "weekly maintenance cocktail" selected by default.
    var recommended: Bool {
        switch self {
        case .freeUpRAM, .flushDNS, .thinSnapshots: true
        default: false
        }
    }

    var isAvailable: Bool {
        switch self {
        case .periodicScripts: FS.fm.isExecutableFile(atPath: "/usr/sbin/periodic")
        case .speedUpMail: MailEnvelope.indexURL != nil
        default: true
        }
    }

    /// Root shell command, or nil when the task runs unprivileged.
    var adminCommand: String? {
        switch self {
        case .freeUpRAM: "/usr/sbin/purge"
        case .thinSnapshots: "/usr/bin/tmutil thinlocalsnapshots / 999999999999 4"
        case .flushDNS: "/usr/bin/dscacheutil -flushcache; /usr/bin/killall -HUP mDNSResponder"
        case .reindexSpotlight: "/usr/bin/mdutil -E /"
        case .periodicScripts: "/usr/sbin/periodic daily weekly monthly"
        case .repairPermissions: "/usr/sbin/diskutil resetUserPermissions / \(getuid())"
        case .speedUpMail: nil
        }
    }
}

enum MailEnvelope {
    static var indexURL: URL? {
        let mail = FS.url("~/Library/Mail")
        return FS.children(mail)
            .filter { $0.lastPathComponent.hasPrefix("V") }
            .sorted { $0.lastPathComponent > $1.lastPathComponent }
            .map { $0.appendingPathComponent("MailData/Envelope Index") }
            .first(where: FS.exists)
    }

    static func vacuum() -> Bool {
        guard NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.mail").isEmpty,
              let index = indexURL else { return false }
        return Shell.run("/usr/bin/sqlite3", [index.path, "VACUUM;"]).ok
    }
}

enum MaintenanceRunner {
    enum Status: Equatable { case pending, running, done, failed(String) }

    /// Runs privileged tasks in a single elevated shell, reporting a marker per task.
    static func run(_ tasks: [MaintenanceTask], update: @escaping @MainActor (MaintenanceTask, Status) -> Void) async {
        let privileged = tasks.filter { $0.adminCommand != nil }
        if !privileged.isEmpty {
            for task in privileged { await update(task, .running) }
            let script = privileged.map { task in
                "( \(task.adminCommand!) ) >/dev/null 2>&1 && echo OK:\(task.rawValue) || echo FAIL:\(task.rawValue)"
            }.joined(separator: "; ")
            let result = await Task.detached { Shell.runAsAdmin(script) }.value
            for task in privileged {
                if result.output.contains("OK:\(task.rawValue)") {
                    await update(task, .done)
                } else {
                    let reason = result.ok ? "The task did not finish successfully." : "You didn't authorize this operation."
                    await update(task, .failed(reason))
                }
            }
        }
        if tasks.contains(.speedUpMail) {
            await update(.speedUpMail, .running)
            let ok = await Task.detached { MailEnvelope.vacuum() }.value
            await update(.speedUpMail, ok ? .done : .failed("Quit Mail and grant Full Disk Access, then try again."))
        }
    }
}
