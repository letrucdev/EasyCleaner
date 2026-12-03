import Foundation

/// Directory tree entry (SpaceLensScanning.SpaceLensFileSystemEntity).
final class FileNode: Identifiable, Hashable {
    let url: URL
    let isDirectory: Bool
    let modified: Date?
    private(set) var size: Int64
    /// Files and folders inside this node, at any depth.
    private(set) var itemCount: Int
    private(set) var children: [FileNode]
    weak var parent: FileNode?

    var id: URL { url }
    var name: String { url.lastPathComponent.isEmpty ? url.path : url.lastPathComponent }

    init(url: URL, isDirectory: Bool, size: Int64, modified: Date?, children: [FileNode] = []) {
        self.url = url
        self.isDirectory = isDirectory
        self.size = size
        self.modified = modified
        self.itemCount = children.reduce(children.count) { $0 + $1.itemCount }
        self.children = children.sorted { $0.size > $1.size }
        self.children.forEach { $0.parent = self }
    }

    var path: [FileNode] {
        var nodes: [FileNode] = [self]
        while let p = nodes.first?.parent { nodes.insert(p, at: 0) }
        return nodes
    }

    /// Detaches this node and subtracts its size from every ancestor.
    func removeFromParent() {
        guard let parent else { return }
        parent.children.removeAll { $0 === self }
        var ancestor: FileNode? = parent
        while let a = ancestor {
            a.size -= size
            a.itemCount -= itemCount + 1
            ancestor = a.parent
        }
        self.parent = nil
    }

    static func == (lhs: FileNode, rhs: FileNode) -> Bool { lhs === rhs }
    func hash(into hasher: inout Hasher) { hasher.combine(ObjectIdentifier(self)) }
}

enum SpaceLensScanner {
    /// Paths skipped when scanning from "/": firmlinked duplicates, other volumes and VM swap,
    /// as observed in SpaceLensScanning ("/System/Volumes/Data/", "/private/var/vm").
    static let skipped: Set<String> = ["/System/Volumes", "/Volumes", "/dev", "/private/var/vm", "/cores"]

    private static let keys: Set<URLResourceKey> = [
        .isDirectoryKey, .isSymbolicLinkKey, .isRegularFileKey,
        .totalFileAllocatedSizeKey, .fileAllocatedSizeKey, .contentModificationDateKey,
    ]

    /// Recursively builds the tree; top-level children of the root are scanned in parallel.
    static func scan(_ root: URL, counter: AtomicCounter) async -> FileNode {
        let entries = (try? FS.fm.contentsOfDirectory(at: root, includingPropertiesForKeys: Array(keys), options: [])) ?? []
        let children = await withTaskGroup(of: FileNode?.self) { group in
            for entry in entries {
                group.addTask { Task.isCancelled ? nil : node(for: entry, counter: counter) }
            }
            var nodes: [FileNode] = []
            for await node in group { if let node { nodes.append(node) } }
            return nodes
        }
        return FileNode(url: root, isDirectory: true, size: children.reduce(0) { $0 + $1.size },
                        modified: FS.modificationDate(root), children: children)
    }

    private static func node(for url: URL, counter: AtomicCounter) -> FileNode? {
        guard !skipped.contains(url.path), !Task.isCancelled,
              let v = try? url.resourceValues(forKeys: keys), v.isSymbolicLink != true else { return nil }
        counter.add()
        if v.isDirectory == true {
            let entries = (try? FS.fm.contentsOfDirectory(at: url, includingPropertiesForKeys: Array(keys), options: [])) ?? []
            let children = entries.compactMap { node(for: $0, counter: counter) }
            return FileNode(url: url, isDirectory: true, size: children.reduce(0) { $0 + $1.size },
                            modified: v.contentModificationDate, children: children)
        }
        let size = Int64(v.totalFileAllocatedSize ?? v.fileAllocatedSize ?? 0)
        return FileNode(url: url, isDirectory: false, size: size, modified: v.contentModificationDate)
    }

    /// Items that must not be removed ("essential system item").
    static func isEssential(_ url: URL) -> Bool {
        let p = url.path
        let roots = ["/System", "/usr", "/bin", "/sbin", "/private", "/Library", "/Applications", "/Users",
                     "/opt", "/etc", "/var", "/tmp"]
        return roots.contains(p) || p.hasPrefix("/System/") || p.hasPrefix("/usr/") && !p.hasPrefix("/usr/local/")
            || p == FS.home.path || p == FS.home.appendingPathComponent("Library").path
    }
}
