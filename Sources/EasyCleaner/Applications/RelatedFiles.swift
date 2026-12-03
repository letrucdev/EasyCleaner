import Foundation

/// Resource groups from `resource_group_*` in ApplicationsModule.
enum ResourceGroup: String, CaseIterable, Identifiable {
    case binaries = "Binaries"
    case preferences = "Preferences"
    case supportingFiles = "Supporting Files"
    case caches = "Caches"
    case container = "Container"
    case logs = "Logs"
    case crashes = "Crashes"
    case loginItems = "Login Items"
    case other = "Other"
    var id: String { rawValue }
}

struct RelatedFile: Identifiable, Hashable {
    let url: URL
    let size: Int64
    let group: ResourceGroup
    var id: URL { url }
}

enum RelatedFilesFinder {
    private struct Location {
        let path: String
        let group: ResourceGroup
        /// Whether the app name (not only the bundle ID) is a valid match here.
        let matchName: Bool
    }

    private static let locations: [Location] = {
        var list: [Location] = []
        for root in ["~/Library", "/Library"] {
            list += [
                Location(path: "\(root)/Application Support", group: .supportingFiles, matchName: true),
                Location(path: "\(root)/Caches", group: .caches, matchName: true),
                Location(path: "\(root)/Preferences", group: .preferences, matchName: false),
                Location(path: "\(root)/Logs", group: .logs, matchName: true),
                Location(path: "\(root)/LaunchAgents", group: .loginItems, matchName: false),
            ]
        }
        list += [
            Location(path: "~/Library/Preferences/ByHost", group: .preferences, matchName: false),
            Location(path: "~/Library/Containers", group: .container, matchName: false),
            Location(path: "~/Library/Group Containers", group: .container, matchName: false),
            Location(path: "~/Library/Application Scripts", group: .container, matchName: false),
            Location(path: "~/Library/Saved Application State", group: .other, matchName: false),
            Location(path: "~/Library/HTTPStorages", group: .other, matchName: false),
            Location(path: "~/Library/WebKit", group: .other, matchName: false),
            Location(path: "~/Library/Cookies", group: .other, matchName: false),
            Location(path: "~/Library/Logs/DiagnosticReports", group: .crashes, matchName: true),
            Location(path: "/Library/LaunchDaemons", group: .loginItems, matchName: false),
            Location(path: "/Library/PrivilegedHelperTools", group: .loginItems, matchName: false),
        ]
        return list
    }()

    static func find(bundleID: String, name: String, appURL: URL?) -> [RelatedFile] {
        var files: [RelatedFile] = []
        if let appURL {
            files.append(RelatedFile(url: appURL, size: FS.allocatedSize(appURL), group: .binaries))
        }
        let id = bundleID.lowercased()
        let appName = name.lowercased()
        for location in locations {
            for url in FS.children(location.path) where matches(url, id: id, name: appName, location: location) {
                files.append(RelatedFile(url: url, size: FS.allocatedSize(url), group: location.group))
            }
        }
        return files
    }

    private static func matches(_ url: URL, id: String, name: String, location: Location) -> Bool {
        let file = url.lastPathComponent.lowercased()
        let stem = BundleIDToken.strip(file)
        if stem == id || stem.hasPrefix(id + ".") { return true }
        // Group containers are prefixed with the team ID: "TEAMID.com.vendor.app".
        if location.group == .container, file.hasSuffix("." + id) { return true }
        guard location.matchName, name.count >= 4 else { return false }
        if location.group == .crashes { return file.hasPrefix(name + "_") || file.hasPrefix(name + "-") }
        return stem == name
    }
}

enum BundleIDToken {
    private static let suffixes = [".plist", ".savedstate", ".binarycookies", ".log", ".crash", ".ips"]

    static func strip(_ fileName: String) -> String {
        for suffix in suffixes where fileName.hasSuffix(suffix) {
            return String(fileName.dropLast(suffix.count))
        }
        return fileName
    }

    /// Reverse-DNS style identifier such as `com.vendor.app`.
    static func isBundleIDLike(_ s: String) -> Bool {
        let parts = s.split(separator: ".")
        // The first label looks like a TLD ("com", "io", "de"); no label is purely numeric ("log.old.0").
        guard parts.count >= 3, let first = parts.first, (2...4).contains(first.count),
              first.allSatisfy(\.isLetter) else { return false }
        return parts.allSatisfy { part in
            !part.isEmpty && !part.allSatisfy(\.isNumber)
                && part.allSatisfy { $0.isLetter || $0.isNumber || $0 == "-" || $0 == "_" }
        }
    }
}
