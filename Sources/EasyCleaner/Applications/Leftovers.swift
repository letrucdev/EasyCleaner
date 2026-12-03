import AppKit
import Foundation

/// Files of applications that are no longer installed (UninstallerScanning.LeftoversFetcher).
struct LeftoverApp: Identifiable {
    let bundleID: String
    let files: [RelatedFile]
    var id: String { bundleID }
    var size: Int64 { files.reduce(0) { $0 + $1.size } }
}

enum LeftoversScanner {
    private static let roots = [
        "~/Library/Application Support", "~/Library/Caches", "~/Library/Preferences",
        "~/Library/Containers", "~/Library/Saved Application State", "~/Library/HTTPStorages",
        "~/Library/WebKit", "~/Library/Cookies", "~/Library/Logs", "~/Library/LaunchAgents",
    ]

    /// Prefixes that belong to the OS or are shared between many apps.
    private static let ignoredPrefixes = [
        "com.apple.", "group.", "systemgroup.", "org.cups.", "com.letrucdev.easycleaner", "com.easycleaner."
    ]

    static func scan(installed: [InstalledApp]) -> [LeftoverApp] {
        let installedIDs = installed.map { $0.bundleID.lowercased() }
        var byID: [String: [URL]] = [:]
        for root in roots {
            for url in FS.children(root) {
                let token = BundleIDToken.strip(url.lastPathComponent.lowercased())
                guard BundleIDToken.isBundleIDLike(token),
                      !ignoredPrefixes.contains(where: token.hasPrefix) else { continue }
                byID[token, default: []].append(url)
            }
        }
        return byID.compactMap { id, urls -> LeftoverApp? in
            if installedIDs.contains(where: { id == $0 || id.hasPrefix($0 + ".") || $0.hasPrefix(id + ".") }) {
                return nil
            }
            // LaunchServices knows apps installed anywhere, not only in the scanned folders.
            if NSWorkspace.shared.urlForApplication(withBundleIdentifier: id) != nil { return nil }
            let files = urls.map { RelatedFile(url: $0, size: FS.allocatedSize($0), group: group(for: $0)) }
                .filter { $0.size > 0 }
            return files.isEmpty ? nil : LeftoverApp(bundleID: id, files: files)
        }
        .sorted { $0.size > $1.size }
    }

    private static func group(for url: URL) -> ResourceGroup {
        switch url.deletingLastPathComponent().lastPathComponent {
        case "Preferences": .preferences
        case "Caches": .caches
        case "Containers": .container
        case "Logs": .logs
        case "LaunchAgents": .loginItems
        case "Application Support": .supportingFiles
        default: .other
        }
    }
}
