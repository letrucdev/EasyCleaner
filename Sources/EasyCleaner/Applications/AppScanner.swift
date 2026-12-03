import AppKit
import Foundation

/// Store filters from `uninstaller_filter_stores_*`.
enum AppStoreSource: String, CaseIterable, Identifiable {
    case appStore = "App Store", steam = "Steam", setapp = "Setapp", battleNet = "Battle.net", other = "Other"
    var id: String { rawValue }
}

/// Vendor filters from `uninstaller_filter_vendors_*`.
enum AppVendor: String, CaseIterable, Identifiable {
    case apple = "Apple", google = "Google", microsoft = "Microsoft", adobe = "Adobe"
    case jetBrains = "JetBrains", macPaw = "MacPaw", other = "Other"
    var id: String { rawValue }

    static func from(bundleID: String) -> AppVendor {
        let id = bundleID.lowercased()
        let prefixes: [(String, AppVendor)] = [
            ("com.apple.", .apple), ("com.google.", .google), ("com.microsoft.", .microsoft),
            ("com.adobe.", .adobe), ("com.jetbrains.", .jetBrains), ("com.macpaw.", .macPaw),
        ]
        return prefixes.first { id.hasPrefix($0.0) }?.1 ?? .other
    }
}

struct InstalledApp: Identifiable, Hashable {
    let url: URL
    let name: String
    let bundleID: String
    let version: String
    let size: Int64
    let lastUsed: Date?
    let store: AppStoreSource
    let vendor: AppVendor
    let sparkleFeed: URL?

    var id: URL { url }

    /// Not opened for over six months ("Unused" filter).
    var isUnused: Bool {
        guard let lastUsed else { return false }
        return lastUsed < Calendar.current.date(byAdding: .month, value: -6, to: .now)!
    }

    var isProtected: Bool {
        bundleID == Bundle.main.bundleIdentifier || url.path.hasPrefix("/System/")
    }
}

enum AppScanner {
    static var searchRoots: [URL] {
        [
            URL(fileURLWithPath: "/Applications"),
            FS.url("~/Applications"),
            FS.url("~/Library/Application Support/Steam/steamapps/common"),
        ]
    }

    /// Finds .app bundles up to two levels deep (e.g. /Applications/Utilities, Setapp, Steam games).
    static func findBundles() -> [URL] {
        var result: [URL] = []
        func visit(_ dir: URL, depth: Int) {
            for child in FS.children(dir) {
                if child.pathExtension == "app" {
                    result.append(child)
                } else if depth < 2, FS.isDirectory(child) {
                    visit(child, depth: depth + 1)
                }
            }
        }
        searchRoots.forEach { visit($0, depth: 0) }
        return result
    }

    static func load(_ url: URL) -> InstalledApp? {
        guard let bundle = Bundle(url: url), let bundleID = bundle.bundleIdentifier else { return nil }
        let info = bundle.infoDictionary ?? [:]
        let name = (info["CFBundleDisplayName"] as? String)
            ?? (info["CFBundleName"] as? String)
            ?? url.deletingPathExtension().lastPathComponent
        let version = (info["CFBundleShortVersionString"] as? String) ?? (info["CFBundleVersion"] as? String) ?? ""
        return InstalledApp(
            url: url, name: name, bundleID: bundleID, version: version,
            size: FS.allocatedSize(url), lastUsed: lastUsedDate(url),
            store: store(for: url), vendor: AppVendor.from(bundleID: bundleID),
            sparkleFeed: (info["SUFeedURL"] as? String).flatMap(URL.init(string:))
        )
    }

    static func store(for url: URL) -> AppStoreSource {
        let path = url.path
        if FS.exists(url.appendingPathComponent("Contents/_MASReceipt/receipt")) { return .appStore }
        if path.contains("/Steam/") { return .steam }
        if path.contains("/Setapp/") { return .setapp }
        if path.contains("Battle.net") || path.contains("Blizzard") { return .battleNet }
        return .other
    }

    static func lastUsedDate(_ url: URL) -> Date? {
        NSMetadataItem(url: url)?.value(forAttribute: NSMetadataItemLastUsedDateKey) as? Date
    }
}

/// Installation files ("Unused DMG Files" / Installers group).
enum InstallerScanner {
    static let extensions: Set<String> = ["dmg", "pkg", "mpkg", "xip", "iso"]

    static func scan() -> [JunkItem] {
        ["~/Downloads", "~/Desktop", "~/Documents"]
            .flatMap { FS.children($0) }
            .filter { extensions.contains($0.pathExtension.lowercased()) }
            .map { JunkItem(url: $0, size: FS.allocatedSize($0)) }
            .sorted { $0.size > $1.size }
    }
}
