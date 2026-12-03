import AppKit
import Foundation

@MainActor
final class ApplicationsViewModel: ObservableObject {
    enum Phase { case intro, scanning, results, working, done }

    enum Section: String, CaseIterable, Identifiable {
        case uninstaller = "Uninstaller", updater = "Updater", leftovers = "Leftovers", installers = "Installers"
        var id: String { rawValue }

        var icon: String {
            switch self {
            case .uninstaller: "square.grid.2x2"
            case .updater: "arrow.down.circle"
            case .leftovers: "folder"
            case .installers: "shippingbox"
            }
        }
    }

    enum Filter: Hashable {
        case all, unused, selected
    }

    enum Sort: String, CaseIterable, Identifiable {
        case name = "Name", size = "Size", lastOpened = "Last Opened"
        var id: String { rawValue }
    }

    @Published var phase: Phase = .intro
    @Published var scanDetail = ""

    @Published var apps: [InstalledApp] = []
    @Published var filter: Filter = .all
    @Published var store: AppStoreSource?
    @Published var vendor: AppVendor?
    @Published var sort: Sort = .size
    @Published var search = ""
    @Published var selectedApps: Set<URL> = []
    @Published var focusedApp: URL?
    @Published private(set) var relatedFiles: [URL: [RelatedFile]] = [:]
    /// Related files the user unchecked; everything else of a selected app is removed.
    @Published var excludedFiles: Set<URL> = []

    @Published var updates: [AppUpdate] = []
    @Published var checkingUpdates = false

    @Published var leftovers: [LeftoverApp] = []
    @Published var selectedLeftovers: Set<URL> = []

    @Published var installers: [JunkItem] = []
    @Published var selectedInstallers: Set<URL> = []

    @Published var workingTitle = ""
    @Published private(set) var doneTitle = ""
    @Published private(set) var doneSummary = ""
    @Published private(set) var failed: [URL] = []

    // MARK: Scan

    func scan() {
        phase = .scanning
        Task {
            scanDetail = "Looking for applications..."
            let bundles = await Task.detached { AppScanner.findBundles() }.value
            var loaded: [InstalledApp] = []
            for (index, url) in bundles.enumerated() {
                scanDetail = "Looking in \(url.lastPathComponent) (\(index + 1)/\(bundles.count))"
                if let app = await Task.detached(operation: { AppScanner.load(url) }).value { loaded.append(app) }
            }
            apps = loaded
            scanDetail = "Looking for app leftovers..."
            leftovers = await Task.detached { LeftoversScanner.scan(installed: loaded) }.value
            // Not pre-selected: CLI tools (e.g. org.swift.swiftpm) also store data under bundle-ID-like names.
            selectedLeftovers = []
            scanDetail = "Looking for installation files..."
            installers = await Task.detached { InstallerScanner.scan() }.value
            phase = .results
            checkUpdates()
        }
    }

    func checkUpdates() {
        checkingUpdates = true
        let snapshot = apps
        Task {
            updates = await UpdateChecker.check(snapshot)
            checkingUpdates = false
        }
    }

    func badge(for section: Section) -> String? {
        guard phase != .intro, phase != .scanning else { return nil }
        switch section {
        case .uninstaller: return "\(apps.count)"
        case .updater: return checkingUpdates ? "…" : "\(updates.count)"
        case .leftovers: return "\(leftovers.count)"
        case .installers: return "\(installers.count)"
        }
    }

    // MARK: Uninstaller

    /// Apps passing the Store and Vendor menus and the given segment.
    private func apps(matching filter: Filter) -> [InstalledApp] {
        apps.filter { app in
            guard store.map({ app.store == $0 }) ?? true, vendor.map({ app.vendor == $0 }) ?? true else { return false }
            switch filter {
            case .all: return true
            case .unused: return app.isUnused
            case .selected: return selectedApps.contains(app.url)
            }
        }
    }

    var totalAppsSize: Int64 { apps.reduce(0) { $0 + $1.size } }

    var visibleApps: [InstalledApp] {
        var list = apps(matching: filter)
        if !search.isEmpty { list = list.filter { $0.name.localizedCaseInsensitiveContains(search) } }
        switch sort {
        case .name: list.sort { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
        case .size: list.sort { $0.size > $1.size }
        case .lastOpened: list.sort { ($0.lastUsed ?? .distantPast) > ($1.lastUsed ?? .distantPast) }
        }
        return list
    }

    func count(_ filter: Filter) -> Int {
        apps(matching: filter).count
    }

    func count(_ store: AppStoreSource) -> Int { apps.filter { $0.store == store }.count }

    func count(_ vendor: AppVendor) -> Int { apps.filter { $0.vendor == vendor }.count }

    func focus(_ app: InstalledApp) {
        focusedApp = app.url
        loadRelated(app)
    }

    private func loadRelated(_ app: InstalledApp) {
        guard relatedFiles[app.url] == nil else { return }
        Task {
            let files = await Task.detached {
                RelatedFilesFinder.find(bundleID: app.bundleID, name: app.name, appURL: app.url)
            }.value
            relatedFiles[app.url] = files
        }
    }

    func toggleApp(_ app: InstalledApp) {
        guard !app.isProtected else { return }
        if selectedApps.contains(app.url) { selectedApps.remove(app.url) } else { selectedApps.insert(app.url); loadRelated(app) }
    }

    func toggleFile(_ file: RelatedFile, of app: InstalledApp) {
        if excludedFiles.contains(file.url) { excludedFiles.remove(file.url) } else { excludedFiles.insert(file.url) }
        if !selectedApps.contains(app.url) { selectedApps.insert(app.url) }
    }

    func isFileChecked(_ file: RelatedFile, of app: InstalledApp) -> Bool {
        selectedApps.contains(app.url) && !excludedFiles.contains(file.url)
    }

    /// Size of the app and the related files that stay checked.
    func removalSize(of app: InstalledApp) -> Int64 {
        let files = relatedFiles[app.url] ?? [RelatedFile(url: app.url, size: app.size, group: .binaries)]
        return files.filter { !excludedFiles.contains($0.url) }.reduce(0) { $0 + $1.size }
    }

    var selectedAppsSize: Int64 {
        apps.filter { selectedApps.contains($0.url) }.reduce(0) { $0 + removalSize(of: $1) }
    }

    func uninstall() {
        let chosen = apps.filter { selectedApps.contains($0.url) && !$0.isProtected }
        guard !chosen.isEmpty else { return }
        phase = .working
        workingTitle = "Uninstalling applications..."
        Task {
            var targets: [URL] = []
            for app in chosen {
                await quit(app)
                var files = relatedFiles[app.url]
                if files == nil {
                    files = await Task.detached {
                        RelatedFilesFinder.find(bundleID: app.bundleID, name: app.name, appURL: app.url)
                    }.value
                }
                targets += (files ?? []).map(\.url).filter { !excludedFiles.contains($0) }
            }
            let outcome = await Remover.moveToTrash(targets)
            let removedApps = chosen.filter { outcome.removed.contains($0.url) }
            apps.removeAll { app in removedApps.contains { $0.url == app.url } }
            updates.removeAll { u in removedApps.contains { $0.url == u.app.url } }
            selectedApps = []
            excludedFiles = []
            focusedApp = nil
            finish(title: "Job done!", summary: "\(removedApps.count) applications successfully uninstalled", outcome: outcome)
        }
    }

    /// Asks running apps to quit (ApplicationsTerminator) and waits briefly.
    private func quit(_ app: InstalledApp) async {
        let running = NSRunningApplication.runningApplications(withBundleIdentifier: app.bundleID)
        guard !running.isEmpty else { return }
        running.forEach { $0.terminate() }
        for _ in 0..<30 where running.contains(where: { !$0.isTerminated }) {
            try? await Task.sleep(for: .milliseconds(100))
        }
    }

    // MARK: Leftovers / Installers

    var selectedLeftoversSize: Int64 {
        leftovers.flatMap(\.files).filter { selectedLeftovers.contains($0.url) }.reduce(0) { $0 + $1.size }
    }

    func leftoverState(_ leftover: LeftoverApp) -> CheckState {
        CheckState(selected: leftover.files.filter { selectedLeftovers.contains($0.url) }.count, total: leftover.files.count)
    }

    func toggleLeftover(_ leftover: LeftoverApp) {
        let urls = leftover.files.map(\.url)
        if leftoverState(leftover) == .on { selectedLeftovers.subtract(urls) } else { selectedLeftovers.formUnion(urls) }
    }

    func removeLeftovers() {
        let targets = Array(selectedLeftovers)
        let size = selectedLeftoversSize
        phase = .working
        workingTitle = "Removing leftovers..."
        Task {
            let outcome = await Remover.moveToTrash(targets)
            let removed = Set(outcome.removed)
            leftovers = leftovers.compactMap { item in
                let rest = item.files.filter { !removed.contains($0.url) }
                return rest.isEmpty ? nil : LeftoverApp(bundleID: item.bundleID, files: rest)
            }
            selectedLeftovers = []
            finish(title: "Cleanup complete!", summary: "\(Fmt.bytes(size)) successfully removed", outcome: outcome)
        }
    }

    var selectedInstallersSize: Int64 {
        installers.filter { selectedInstallers.contains($0.url) }.reduce(0) { $0 + $1.size }
    }

    func removeInstallers() {
        let targets = Array(selectedInstallers)
        let size = selectedInstallersSize
        phase = .working
        workingTitle = "Removing installation files..."
        Task {
            let outcome = await Remover.moveToTrash(targets)
            installers.removeAll { outcome.removed.contains($0.url) }
            selectedInstallers = []
            finish(title: "Cleanup complete!", summary: "\(Fmt.bytes(size)) of Installation Files Removed", outcome: outcome)
        }
    }

    private func finish(title: String, summary: String, outcome: Remover.Outcome) {
        doneTitle = title
        doneSummary = summary
        failed = outcome.failed
        phase = .done
    }

    func backToResults() {
        failed = []
        phase = .results
    }

    func toggle(_ url: URL, in set: inout Set<URL>) {
        if set.contains(url) { set.remove(url) } else { set.insert(url) }
    }
}
