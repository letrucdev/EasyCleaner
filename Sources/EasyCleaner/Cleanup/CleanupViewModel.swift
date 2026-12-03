import Foundation

@MainActor
final class CleanupViewModel: ObservableObject {
    enum Phase { case intro, scanning, results, cleaning, done }

    enum ItemSort: String, CaseIterable, Identifiable {
        case size = "Size", name = "Name"
        var id: String { rawValue }
    }

    @Published var phase: Phase = .intro
    @Published var progress: Double = 0
    @Published var currentTask = ""
    @Published var groups: [JunkGroup] = []
    @Published var selection: Set<URL> = []
    @Published var reviewGroupID: String?
    @Published var showModelWarning = false
    @Published var itemSearch = ""
    @Published var itemSort: ItemSort = .size
    @Published private(set) var lastScanned: Date?
    /// Category the pending clean is limited to; nil cleans the whole selection.
    @Published private(set) var cleanScope: CleanupCategory?
    @Published private(set) var cleanedSize: Int64 = 0
    @Published private(set) var failed: [URL] = []

    private var scanTask: Task<Void, Never>?

    var totalSize: Int64 { groups.reduce(0) { $0 + $1.total } }
    var selectedSize: Int64 { allItems.filter { selection.contains($0.url) }.reduce(0) { $0 + $1.size } }
    private var allItems: [JunkItem] { groups.flatMap(\.items) }

    func groups(in category: CleanupCategory) -> [JunkGroup] {
        groups.filter { $0.rule.category == category }
    }

    func size(of category: CleanupCategory, selectedOnly: Bool = false) -> Int64 {
        groups(in: category).flatMap(\.items)
            .filter { !selectedOnly || selection.contains($0.url) }
            .reduce(0) { $0 + $1.size }
    }

    func selectedSize(in scope: CleanupCategory?) -> Int64 {
        scope.map { size(of: $0, selectedOnly: true) } ?? selectedSize
    }

    /// Groups of the category with at least one selected item.
    func selectedGroupCount(in category: CleanupCategory) -> Int {
        groups(in: category).filter { state(of: $0) != .off }.count
    }

    /// Rules of the category that were scanned and found nothing.
    func emptyRules(in category: CleanupCategory) -> [CleanupRule] {
        CleanupRules.all.filter { rule in rule.category == category && !groups.contains { $0.rule.id == rule.id } }
    }

    /// Items of a group filtered by the toolbar search and ordered by the toolbar sort.
    func visibleItems(in group: JunkGroup) -> [JunkItem] {
        var items = group.items
        if !itemSearch.isEmpty {
            items = items.filter { $0.url.lastPathComponent.localizedCaseInsensitiveContains(itemSearch) }
        }
        if itemSort == .name {
            items.sort { $0.url.lastPathComponent.localizedStandardCompare($1.url.lastPathComponent) == .orderedAscending }
        }
        return items
    }

    func scan() {
        phase = .scanning
        groups = []
        selection = []
        progress = 0
        scanTask = Task {
            let rules = CleanupRules.all
            for (index, rule) in rules.enumerated() {
                if Task.isCancelled { break }
                currentTask = rule.title
                let group = await Task.detached(priority: .userInitiated) { CleanupScanner.scan(rule) }.value
                if !group.items.isEmpty {
                    groups.append(group)
                    if rule.autoSelect { selection.formUnion(group.items.map(\.url)) }
                }
                progress = Double(index + 1) / Double(rules.count)
            }
            lastScanned = .now
            phase = .results
        }
    }

    func stopScan() {
        scanTask?.cancel()
    }

    func state(of group: JunkGroup) -> CheckState {
        CheckState(selected: group.items.filter { selection.contains($0.url) }.count, total: group.items.count)
    }

    func state(of category: CleanupCategory) -> CheckState {
        let items = groups(in: category).flatMap(\.items)
        return CheckState(selected: items.filter { selection.contains($0.url) }.count, total: items.count)
    }

    func toggle(_ group: JunkGroup) {
        setSelected(group.items, state(of: group) != .on)
    }

    func toggle(_ category: CleanupCategory) {
        setSelected(groups(in: category).flatMap(\.items), state(of: category) != .on)
    }

    func toggle(_ item: JunkItem) {
        if selection.contains(item.url) { selection.remove(item.url) } else { selection.insert(item.url) }
    }

    private func setSelected(_ items: [JunkItem], _ on: Bool) {
        let urls = items.map(\.url)
        if on { selection.formUnion(urls) } else { selection.subtract(urls) }
    }

    private func targets(in scope: CleanupCategory?) -> [JunkItem] {
        (scope.map { groups(in: $0) } ?? groups).flatMap(\.items).filter { selection.contains($0.url) }
    }

    /// Asks for confirmation first when local AI models are selected, as the original does.
    func requestClean(in scope: CleanupCategory? = nil) {
        cleanScope = scope
        let models = Set(groups.first { $0.rule.id == "localModels" }?.items.map(\.url) ?? [])
        if targets(in: scope).contains(where: { models.contains($0.url) }) {
            showModelWarning = true
        } else {
            clean()
        }
    }

    func clean() {
        let targets = targets(in: cleanScope)
        guard !targets.isEmpty else { return }
        phase = .cleaning
        Task {
            let outcome = await Remover.moveToTrash(targets.map(\.url))
            let removed = Set(outcome.removed)
            cleanedSize = targets.filter { removed.contains($0.url) }.reduce(0) { $0 + $1.size }
            // Keep the rest of the results so other categories can still be reviewed.
            groups = groups.compactMap { group in
                let rest = group.items.filter { !removed.contains($0.url) }
                return rest.isEmpty ? nil : JunkGroup(rule: group.rule, items: rest)
            }
            selection.subtract(removed)
            failed = outcome.failed
            phase = .done
        }
    }

    func backToResults() {
        failed = []
        phase = .results
    }

    func reset() {
        phase = .intro
        groups = []
        selection = []
        failed = []
    }
}
