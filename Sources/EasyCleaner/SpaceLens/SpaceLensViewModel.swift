import AppKit
import Foundation

@MainActor
final class SpaceLensViewModel: ObservableObject {
    enum Phase { case intro, scanning, results, removing, done }

    @Published var phase: Phase = .intro
    @Published var scanTarget: URL = FS.home
    @Published var scannedItems = 0
    @Published private(set) var root: FileNode?
    @Published private(set) var current: FileNode?
    @Published var selection: Set<FileNode> = []
    @Published var showReview = false
    @Published private(set) var volume: VolumeStats?
    @Published private(set) var scanDuration: TimeInterval = 0
    @Published private(set) var removedSize: Int64 = 0
    @Published private(set) var failed: [URL] = []
    /// Bumped whenever the tree mutates so views re-read node sizes.
    @Published private(set) var revision = 0

    private var back: [FileNode] = []
    private var forward: [FileNode] = []
    private var scanTask: Task<Void, Never>?

    var canGoBack: Bool { !back.isEmpty }
    var canGoForward: Bool { !forward.isEmpty }

    /// Returns whether a folder was chosen.
    @discardableResult
    func chooseFolder() -> Bool {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.directoryURL = scanTarget
        panel.prompt = "Choose"
        guard panel.runModal() == .OK, let url = panel.url else { return false }
        scanTarget = url
        return true
    }

    func scan(_ target: URL) {
        scanTarget = target
        scan()
    }

    /// "Home", the startup volume's name, or the folder's name.
    var targetName: String {
        if scanTarget.path == FS.home.path { return "Home" }
        if scanTarget.path == "/" { return VolumeStats.of()?.name ?? "Macintosh HD" }
        return FS.fm.displayName(atPath: scanTarget.path)
    }

    /// Name shown in the path; the scanned folder goes by `targetName`.
    func displayName(of node: FileNode) -> String {
        node === root ? targetName : node.name
    }

    func scan() {
        phase = .scanning
        scannedItems = 0
        selection = []
        back = []
        forward = []
        let target = scanTarget
        let started = Date()
        let counter = AtomicCounter()
        let ticker = Task {
            while !Task.isCancelled {
                scannedItems = counter.current
                try? await Task.sleep(for: .milliseconds(150))
            }
        }
        scanTask = Task {
            let tree = await Task.detached(priority: .userInitiated) {
                await SpaceLensScanner.scan(target, counter: counter)
            }.value
            ticker.cancel()
            scannedItems = counter.current
            scanDuration = Date().timeIntervalSince(started)
            root = tree
            current = tree
            volume = VolumeStats.of(target)
            phase = .results
        }
    }

    func stopScan() {
        scanTask?.cancel()
        phase = .intro
    }

    // MARK: Navigation (SpaceLensNavigationHistory)

    func open(_ node: FileNode) {
        guard node.isDirectory, node !== current, let current else { return }
        back.append(current)
        forward = []
        self.current = node
    }

    func goBack() {
        guard let previous = back.popLast(), let current else { return }
        forward.append(current)
        self.current = previous
    }

    func goForward() {
        guard let next = forward.popLast(), let current else { return }
        back.append(current)
        self.current = next
    }

    // MARK: Selection

    func isSelected(_ node: FileNode) -> Bool {
        node.path.contains { selection.contains($0) }
    }

    func toggle(_ node: FileNode) {
        guard !SpaceLensScanner.isEssential(node.url) else { return }
        if selection.contains(node) {
            selection.remove(node)
        } else if !isSelected(node) {
            // Selecting a folder supersedes selections inside it.
            selection = selection.filter { !$0.path.contains(node) }
            selection.insert(node)
        }
    }

    var selectedSize: Int64 { selection.reduce(0) { $0 + $1.size } }

    func remove() {
        let nodes = Array(selection)
        guard !nodes.isEmpty else { return }
        showReview = false
        phase = .removing
        Task {
            let outcome = await Remover.moveToTrash(nodes.map(\.url))
            let removed = Set(outcome.removed)
            removedSize = 0
            for node in nodes where removed.contains(node.url) {
                removedSize += node.size
                if let current, current.path.contains(node) { self.current = node.parent }
                back.removeAll { $0.path.contains(node) }
                forward.removeAll { $0.path.contains(node) }
                node.removeFromParent()
            }
            failed = outcome.failed
            selection = []
            volume = VolumeStats.of(scanTarget)
            revision += 1
            phase = .done
        }
    }

    func backToResults() {
        failed = []
        phase = .results
    }

    func startOver() {
        root = nil
        current = nil
        selection = []
        phase = .intro
    }
}
