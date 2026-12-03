import AppKit
import Foundation

/// An available update (UpdaterScanning.ApplicationUpdate). Sources follow the original's
/// SparkleAppUpdater and MASAppUpdater.
struct AppUpdate: Identifiable {
    enum Source { case appStore(URL), sparkle }
    let app: InstalledApp
    let newVersion: String
    let source: Source
    let releaseNotes: String?
    var id: URL { app.url }

    var sourceName: String {
        switch source {
        case .appStore: "App Store"
        case .sparkle: "Developer website"
        }
    }
}

enum UpdateChecker {
    static func isNewer(_ candidate: String, than current: String) -> Bool {
        candidate.compare(current, options: .numeric) == .orderedDescending
    }

    static func check(_ apps: [InstalledApp]) async -> [AppUpdate] {
        await withTaskGroup(of: AppUpdate?.self) { group in
            for app in apps where app.vendor != .apple || app.store == .appStore {
                group.addTask {
                    if app.store == .appStore { return await appStore(app) }
                    if app.sparkleFeed != nil { return await sparkle(app) }
                    return nil
                }
            }
            var updates: [AppUpdate] = []
            for await update in group { if let update { updates.append(update) } }
            return updates.sorted { $0.app.name.localizedCaseInsensitiveCompare($1.app.name) == .orderedAscending }
        }
    }

    private static func appStore(_ app: InstalledApp) async -> AppUpdate? {
        guard var components = URLComponents(string: "https://itunes.apple.com/lookup") else { return nil }
        components.queryItems = [URLQueryItem(name: "bundleId", value: app.bundleID)]
        if let region = Locale.current.region?.identifier {
            components.queryItems?.append(URLQueryItem(name: "country", value: region))
        }
        guard let url = components.url,
              let (data, _) = try? await URLSession.shared.data(from: url),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let result = (json["results"] as? [[String: Any]])?.first,
              let version = result["version"] as? String,
              isNewer(version, than: app.version),
              let page = (result["trackViewUrl"] as? String).flatMap(URL.init(string:)) else { return nil }
        return AppUpdate(app: app, newVersion: version, source: .appStore(page), releaseNotes: result["releaseNotes"] as? String)
    }

    private static func sparkle(_ app: InstalledApp) async -> AppUpdate? {
        guard let feed = app.sparkleFeed,
              let (data, _) = try? await URLSession.shared.data(from: feed) else { return nil }
        let parser = AppcastParser(data: data)
        guard let latest = parser.latestVersion(), isNewer(latest, than: app.version) else { return nil }
        return AppUpdate(app: app, newVersion: latest, source: .sparkle, releaseNotes: nil)
    }

    @MainActor
    static func open(_ update: AppUpdate) {
        switch update.source {
        case .appStore(let page):
            let store = URL(string: page.absoluteString.replacingOccurrences(of: "https://", with: "macappstore://"))
            NSWorkspace.shared.open(store ?? page)
        case .sparkle:
            // Sparkle apps install their own updates; launching them triggers the update check.
            NSWorkspace.shared.openApplication(at: update.app.url, configuration: .init())
        }
    }
}

/// Minimal Sparkle appcast reader: collects every `sparkle:shortVersionString` / `sparkle:version`.
final class AppcastParser: NSObject, XMLParserDelegate {
    private let parser: XMLParser
    private var versions: [String] = []
    private var element = ""
    private var text = ""
    private var itemShort: String?
    private var itemBuild: String?

    init(data: Data) {
        parser = XMLParser(data: data)
        super.init()
        parser.delegate = self
    }

    func latestVersion() -> String? {
        parser.parse()
        return versions.max { $0.compare($1, options: .numeric) == .orderedAscending }
    }

    func parser(_ parser: XMLParser, didStartElement name: String, namespaceURI: String?,
                qualifiedName: String?, attributes: [String: String] = [:]) {
        element = name
        text = ""
        if name == "item" { itemShort = nil; itemBuild = nil }
        if name == "enclosure" {
            itemShort = attributes["sparkle:shortVersionString"] ?? itemShort
            itemBuild = attributes["sparkle:version"] ?? itemBuild
        }
    }

    func parser(_ parser: XMLParser, foundCharacters string: String) { text += string }

    func parser(_ parser: XMLParser, didEndElement name: String, namespaceURI: String?, qualifiedName: String?) {
        let value = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if name == "sparkle:shortVersionString", !value.isEmpty { itemShort = value }
        if name == "sparkle:version", !value.isEmpty { itemBuild = value }
        if name == "item", let version = itemShort ?? itemBuild { versions.append(version) }
    }
}
