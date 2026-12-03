import SwiftUI

struct SpaceLensView: View {
    @ObservedObject var model: SpaceLensViewModel
    private let tint = Palette.accent

    var body: some View {
        Group {
            switch model.phase {
            case .intro: intro
            case .scanning:
                ScanningView(tint: tint, title: "Visualizing your storage space...",
                             subtitle: "\(model.scannedItems.formatted()) items scanned",
                             detail: model.scanTarget.path, onStop: model.stopScan)
            case .results: results
            case .removing:
                ScanningView(tint: tint, title: "Removing files...", subtitle: "Moving items to the Trash.")
            case .done:
                CompletionView(
                    tint: tint, failed: model.failed, successTitle: "Removal complete!",
                    summary: "\(Fmt.bytes(model.removedSize)) successfully removed",
                    failureTitle: "Removal failed...",
                    failureDescription: "Some files were not removed. Please make sure none of your apps are using them and try again.",
                    onDone: model.backToResults
                )
            }
        }
        .navigationTitle(title)
        .navigationSubtitle(subtitle)
        .toolbar { toolbar }
        .sheet(isPresented: $model.showReview) { SpaceLensReviewSheet(model: model) }
    }

    /// "Home › Downloads" while browsing results.
    private var title: String {
        guard model.phase == .results, let current = model.current else { return "Space Lens" }
        return current.path.map { model.displayName(of: $0) }.joined(separator: " › ")
    }

    private var subtitle: String {
        if model.phase == .intro { return "Not scanned yet" }
        guard model.phase == .results, let current = model.current else { return "" }
        return "\(Fmt.bytes(current.size)) · \(Fmt.count(current.itemCount, "item")) · scanned in \(Fmt.duration(model.scanDuration))"
    }

    @ToolbarContentBuilder
    private var toolbar: some ToolbarContent {
        if model.phase == .results {
            ToolbarItemGroup(placement: .navigation) {
                Button(action: model.goBack) { Label("Back", systemImage: "chevron.left") }
                    .disabled(!model.canGoBack)
                    .keyboardShortcut("[", modifiers: .command)
                    .help("Back")
                Button(action: model.goForward) { Label("Forward", systemImage: "chevron.right") }
                    .disabled(!model.canGoForward)
                    .keyboardShortcut("]", modifiers: .command)
                    .help("Forward")
            }
            ToolbarItem {
                Menu {
                    Button("Home") { model.scan(FS.home) }
                    Button(VolumeStats.of()?.name ?? "Macintosh HD") { model.scan(URL(fileURLWithPath: "/")) }
                    Divider()
                    Button("Choose Folder…") { if model.chooseFolder() { model.scan() } }
                } label: {
                    Label(model.targetName, systemImage: "folder").labelStyle(.titleAndIcon)
                }
                .help("Choose what to scan")
            }
        }
        ToolbarItem {
            let scanned = model.phase != .intro
            Button(action: model.scan) { Label(scanned ? "Scan Again" : "Scan", systemImage: "arrow.clockwise") }
                .help(scanned ? "Scan again" : "Scan")
                .disabled(model.phase == .scanning || model.phase == .removing)
        }
    }

    private var intro: some View {
        let home = model.scanTarget.path == FS.home.path
        let disk = model.scanTarget.path == "/"
        return ModuleStartView(
            title: "See what takes up space",
            subtitle: "Space Lens maps a folder as bubbles sized by the space each item takes, so large files stand out.",
            footerDetail: "Scanning \(model.targetName) can take a few minutes. Nothing is removed until you review it.",
            action: model.scan
        ) {
            SectionTitle(title: "Folder to scan", isFirst: true)
            GroupedBox {
                targetRow("Home", detail: "Everything in your user folder.", icon: "house", selected: home) {
                    model.scanTarget = FS.home
                }
                targetRow(VolumeStats.of()?.name ?? "Macintosh HD", detail: "The whole startup disk. Takes longer.",
                          icon: "internaldrive", selected: disk) {
                    model.scanTarget = URL(fileURLWithPath: "/")
                }
                targetRow("Other Folder…",
                          detail: home || disk ? "Choose any folder." : (model.scanTarget.path as NSString).abbreviatingWithTildeInPath,
                          icon: "folder", selected: !home && !disk, isLast: true) {
                    model.chooseFolder()
                }
            }
        }
    }

    private func targetRow(_ title: String, detail: String, icon: String, selected: Bool, isLast: Bool = false,
                           action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 12) {
                IconTile(systemImage: icon, color: selected ? Palette.accent : Palette.gray, size: 30)
                VStack(alignment: .leading, spacing: 0) {
                    Text(title).fontWeight(.semibold)
                    Text(detail).font(.callout).foregroundStyle(Palette.secondaryText)
                        .lineLimit(1).truncationMode(.middle)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                if selected {
                    Image(systemName: "checkmark").fontWeight(.semibold).foregroundStyle(Palette.accent)
                }
            }
            .padding(.vertical, 8)
            .frame(minHeight: 56)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .rowSeparator(Palette.separator, visible: !isLast)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    @ViewBuilder
    private var results: some View {
        if let current = model.current {
            VStack(spacing: 0) {
                if current.children.isEmpty {
                    ContentUnavailableView {
                        Label("Too empty to visualize...", systemImage: "circle.dashed")
                    } description: {
                        Text("Try scanning a more substantial folder to preview its contents.")
                    } actions: {
                        Button("Start Over", action: model.startOver).buttonBorderShape(.capsule)
                    }
                } else {
                    HStack(spacing: 16) {
                        BubbleMap(model: model, node: current)
                        SpaceLensList(model: model, node: current).frame(width: 300)
                    }
                    .padding(EdgeInsets(top: 4, leading: 24, bottom: 16, trailing: 24))
                }
                if let volume = model.volume {
                    VolumeIndicator(volume: volume, selected: model.selectedSize)
                        .padding(EdgeInsets(top: 0, leading: 24, bottom: 14, trailing: 24))
                }
            }
            .safeAreaInset(edge: .bottom, spacing: 0) {
                let count = model.selection.count
                ActionFooter(summary: count == 0 ? "No items selected." : "\(Fmt.count(count, "item")) selected, \(Fmt.bytes(model.selectedSize)).",
                             detail: "Double-click a folder to open it.") {
                    Button("Review and Remove") { model.showReview = true }
                        .buttonStyle(.borderedProminent).tint(tint)
                        .disabled(count == 0)
                }
            }
            .id(model.revision)
        }
    }
}

/// Used / Selected / Purgeable / Free bar (space_lens_indicator_*).
private struct VolumeIndicator: View {
    let volume: VolumeStats
    let selected: Int64

    var body: some View {
        let used = max(volume.used - volume.purgeable - selected, 0)
        VStack(alignment: .leading, spacing: 8) {
            StackedBar(segments: [(Double(used), Palette.gray), (Double(selected), Palette.accent),
                                  (Double(volume.purgeable), Palette.teal), (Double(volume.available), Palette.track)])
            HStack(spacing: 18) {
                Text(volume.name).fontWeight(.semibold).foregroundStyle(.primary)
                LegendItem(color: Palette.gray, title: "Used \(Fmt.bytes(used))")
                LegendItem(color: Palette.accent, title: "Selected \(Fmt.bytes(selected))")
                LegendItem(color: Palette.teal, title: "Purgeable \(Fmt.bytes(volume.purgeable))")
                LegendItem(color: Palette.free, title: "Free \(Fmt.bytes(volume.available))")
            }
            .font(.callout)
            .foregroundStyle(Palette.secondaryText)
        }
        .accessibilityElement(children: .combine)
    }
}

private struct SpaceLensList: View {
    @ObservedObject var model: SpaceLensViewModel
    let node: FileNode

    var body: some View {
        let largest = Double(max(node.children.first?.size ?? 1, 1))
        ListBox(cornerRadius: 14) {
            ListHeader {
                Text("Name").frame(maxWidth: .infinity, alignment: .leading)
                Text("Size")
            }
            ScrollView {
                LazyVStack(spacing: 0) {
                    ForEach(node.children) { row($0, fraction: Double($0.size) / largest) }
                }
            }
        }
    }

    private func row(_ child: FileNode, fraction: Double) -> some View {
        let selected = model.isSelected(child)
        let essential = SpaceLensScanner.isEssential(child.url)
        return HStack(spacing: 10) {
            CheckBox(state: selected ? .on : .off, label: "Select \(child.name)") { model.toggle(child) }
                .disabled(essential)
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 8) {
                    HStack(spacing: 6) {
                        Image(systemName: child.isDirectory ? "folder" : "doc").foregroundStyle(Palette.accent)
                        Text(child.name).lineLimit(1).truncationMode(.middle)
                    }
                    Spacer(minLength: 0)
                    Text(Fmt.bytes(child.size)).monospacedDigit()
                }
                CapacityBar(fraction: fraction, track: selected ? Palette.highlightTrack : Palette.separator, height: 4)
            }
        }
        .padding(.horizontal, 14)
        .frame(minHeight: 50)
        .background(selected ? Palette.highlight : .clear)
        .rowSeparator()
        .contentShape(Rectangle())
        .onTapGesture(count: 2) { model.open(child) }
        .help(essential ? "This is an essential system item and it cannot be deleted." : child.url.path)
        .contextMenu {
            if child.isDirectory { Button("Open") { model.open(child) } }
            Button("Reveal in Finder") { FS.reveal(child.url) }
        }
    }
}

private struct BubbleMap: View {
    @ObservedObject var model: SpaceLensViewModel
    let node: FileNode
    private let maxBubbles = 36

    var body: some View {
        GeometryReader { geo in
            let (items, otherSize) = bubbleItems()
            let sizes = items.map { Double($0.size) } + (otherSize > 0 ? [Double(otherSize)] : [])
            let circles = BubbleLayout.pack(sizes: sizes, in: geo.size)
            ZStack(alignment: .topLeading) {
                ForEach(Array(circles.enumerated()), id: \.offset) { index, circle in
                    if index < items.count {
                        bubble(items[index], circle: circle)
                    } else {
                        otherBubble(size: otherSize, circle: circle)
                    }
                }
            }
        }
        .padding(12)
        .background(Palette.card, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .accessibilityLabel("Bubble map of \(model.displayName(of: node))")
    }

    private func bubbleItems() -> ([FileNode], Int64) {
        let threshold = Double(node.size) * 0.004
        let shown = Array(node.children.filter { Double($0.size) >= threshold && $0.size > 0 }.prefix(maxBubbles))
        let shownSize = shown.reduce(0) { $0 + $1.size }
        return (shown, node.size - shownSize)
    }

    private func bubble(_ child: FileNode, circle: BubbleLayout.Circle) -> some View {
        let selected = model.isSelected(child)
        let r = circle.radius
        return ZStack {
            Circle().fill(selected ? Palette.accent : Palette.highlight)
            if !selected { Circle().strokeBorder(Palette.highlightBorder) }
            VStack(spacing: 0) {
                if r > 85 {
                    Image(systemName: child.isDirectory ? "folder" : "doc")
                        .font(.system(size: 18))
                        .padding(.bottom, 6)
                }
                if r > 45 {
                    Text(child.name)
                        .font(.system(size: r > 100 ? 15 : r > 70 ? 13 : 12, weight: .semibold))
                        .lineLimit(1)
                }
                if r > 22 {
                    Text(Fmt.bytes(child.size))
                        .font(.system(size: r > 100 ? 13 : r > 70 ? 12 : 11, weight: r > 45 ? .regular : .semibold))
                        .monospacedDigit()
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                        .foregroundStyle(selected ? Color.white : Palette.highlightSecondaryText)
                }
            }
            .foregroundStyle(selected ? Color.white : Color.primary)
            .padding(.horizontal, 6)
            .frame(width: r * 1.6)
        }
        .frame(width: r * 2, height: r * 2)
        .contentShape(Circle())
        .position(circle.center)
        .help("\(child.name)\nSize: \(Fmt.bytes(child.size))" + (child.modified.map { "\nModified: \(Fmt.date.string(from: $0))" } ?? ""))
        .onTapGesture(count: 2) { model.open(child) }
        .onTapGesture { model.toggle(child) }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(child.name), \(child.isDirectory ? "folder" : "file"), \(Fmt.bytes(child.size))")
        .accessibilityAddTraits(selected ? [.isButton, .isSelected] : .isButton)
        .contextMenu {
            if child.isDirectory { Button("Open") { model.open(child) } }
            Button(selected ? "Deselect" : "Select") { model.toggle(child) }
            Button("Reveal in Finder") { FS.reveal(child.url) }
        }
    }

    private func otherBubble(size: Int64, circle: BubbleLayout.Circle) -> some View {
        ZStack {
            Circle().fill(Palette.background)
            Circle().strokeBorder(Palette.dashedBorder, style: StrokeStyle(lineWidth: 1.5, dash: [4, 3]))
            if circle.radius > 28 {
                VStack(spacing: 0) {
                    Text("Other items").font(.system(size: 12, weight: .semibold))
                    Text(Fmt.bytes(size)).font(.system(size: 11)).monospacedDigit().foregroundStyle(Palette.secondaryText)
                }
            }
        }
        .frame(width: circle.radius * 2, height: circle.radius * 2)
        .position(circle.center)
        .help("Various files and folders taking up space")
        .accessibilityElement(children: .combine)
    }
}

private struct SpaceLensReviewSheet: View {
    @ObservedObject var model: SpaceLensViewModel
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Review Items Before Removal").font(.title2.weight(.semibold)).padding(20)
            ListBox {
                ScrollView {
                    LazyVStack(spacing: 0) {
                        ForEach(Array(model.selection).sorted { $0.size > $1.size }) { node in
                            FileRow(url: node.url, size: node.size, checked: true) { model.toggle(node) }
                        }
                    }
                }
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 16)
            ActionFooter(summary: "\(Fmt.bytes(model.selectedSize)) selected.", detail: "Items move to the Trash.") {
                Button("Cancel") { dismiss() }
                    .buttonStyle(.bordered)
                Button("Remove", action: model.remove)
                    .buttonStyle(.borderedProminent).tint(Palette.accent)
                    .keyboardShortcut(.defaultAction)
                    .disabled(model.selection.isEmpty)
            }
        }
        .frame(width: 640, height: 480)
        .background(Palette.background)
    }
}
