import SwiftUI

extension CleanupCategory {
    var tint: Color {
        switch self {
        case .systemJunk: Palette.accent
        case .mailAttachments: Palette.teal
        case .trashBins: Palette.gray
        case .aiClutter: Palette.purple
        }
    }
}

struct CleanupView: View {
    @ObservedObject var model: CleanupViewModel
    /// Category chosen in the sidebar; nil shows the overview.
    let focus: CleanupCategory?
    let onReview: (CleanupCategory?) -> Void
    private let tint = Palette.accent

    var body: some View {
        Group {
            switch model.phase {
            case .intro:
                if let focus {
                    ModuleStartView(title: focus.title, subtitle: focus.detail, action: model.scan) {
                        let rules = CleanupRules.all.filter { $0.category == focus }
                        SectionTitle(title: "What EasyCleaner checks", isFirst: true)
                        GroupedBox {
                            ForEach(rules, id: \.id) { rule in
                                FeatureRow(title: rule.title, detail: rule.detail, isLast: rule.id == rules.last?.id)
                            }
                        }
                    }
                } else {
                    ModuleStartView(
                        title: "Find junk on your Mac",
                        subtitle: "EasyCleaner checks the four categories below. You review everything it finds before anything moves to the Trash.",
                        showsDiskAccessBanner: true, action: model.scan
                    ) { cards }
                }
            case .scanning:
                ScanningView(
                    tint: tint, title: "Looking for junk...", subtitle: "Looking for junk and unneeded files.",
                    detail: model.currentTask, progress: model.progress, onStop: model.stopScan
                )
            case .results:
                if let focus {
                    CleanupCategoryReview(model: model, category: focus, tint: tint)
                } else {
                    overview
                }
            case .cleaning:
                ScanningView(tint: tint, title: "Cleaning \(Fmt.bytes(model.selectedSize(in: model.cleanScope)))...",
                             subtitle: "Moving items to the Trash.")
            case .done:
                CompletionView(
                    tint: tint, failed: model.failed, successTitle: "Cleanup complete!",
                    summary: "\(Fmt.bytes(model.cleanedSize)) successfully cleaned",
                    onDone: { model.backToResults(); onReview(nil) }
                )
            }
        }
        .navigationTitle(focus?.title ?? "Junk Cleanup")
        .navigationSubtitle(subtitle)
        .toolbar { toolbar }
        .alert("Removing local models may affect your projects", isPresented: $model.showModelWarning) {
            Button("Cancel", role: .cancel) {}
            Button("Continue", role: .destructive) { model.clean() }
        } message: {
            Text("Selected models may still be used by your projects. Removing them could cause errors until you download them again.")
        }
    }

    private var subtitle: String {
        if model.phase == .intro { return "Not scanned yet" }
        guard model.phase == .results else { return "" }
        if let focus {
            return "\(Fmt.bytes(model.size(of: focus))) in \(Fmt.count(model.groups(in: focus).count, "group"))"
        }
        return model.lastScanned.map { "Last scanned \(Fmt.moment($0))" } ?? ""
    }

    @ToolbarContentBuilder
    private var toolbar: some ToolbarContent {
        if model.phase == .results, focus != nil {
            ToolbarItem(placement: .navigation) {
                Button { onReview(nil) } label: {
                    Label("Back to Junk Cleanup", systemImage: "chevron.left")
                }
                .help("Back to Junk Cleanup")
            }
            ToolbarItem {
                SortMenu(selection: $model.itemSort)
            }
        }
        ToolbarItem {
            let scanned = model.phase != .intro
            Button(action: model.scan) { Label(scanned ? "Scan Again" : "Scan", systemImage: "arrow.clockwise") }
                .help(scanned ? "Scan again" : "Scan")
                .disabled(model.phase == .scanning || model.phase == .cleaning)
        }
    }

    /// Categories with the most junk first, as in the summary bar; ties keep the sidebar order.
    private var categoriesBySize: [CleanupCategory] {
        let all = CleanupCategory.allCases
        return all.sorted { a, b in
            let (sizeA, sizeB) = (model.size(of: a), model.size(of: b))
            return sizeA != sizeB ? sizeA > sizeB : all.firstIndex(of: a)! < all.firstIndex(of: b)!
        }
    }

    @ViewBuilder
    private var overview: some View {
        if model.groups.isEmpty {
            CompletionView(tint: tint, failed: [], successTitle: "Your Mac is pure!",
                           summary: "There’s nothing to be cleaned from your system.", onDone: model.reset)
        } else {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    FullDiskAccessBanner()
                    summary
                        .padding(.top, 28)
                        .padding(.bottom, 24)
                    cards
                }
                .padding(EdgeInsets(top: 4, leading: 24, bottom: 24, trailing: 24))
            }
            .safeAreaInset(edge: .bottom, spacing: 0) {
                ActionFooter(summary: "\(Fmt.bytes(model.selectedSize)) selected.",
                             detail: "Items move to the Trash and can be restored.") {
                    Button("Review All") { onReview(categoriesBySize.first) }
                        .buttonStyle(.bordered)
                    Button("Clean") { model.requestClean() }
                        .buttonStyle(.borderedProminent).tint(tint)
                        .disabled(model.selection.isEmpty)
                }
            }
        }
    }

    private var summary: some View {
        let found = categoriesBySize.filter { model.size(of: $0) > 0 }
        return HStack(alignment: .bottom, spacing: 40) {
            VStack(alignment: .leading, spacing: 0) {
                Text("Ready to clean")
                    .foregroundStyle(Palette.secondaryText)
                    .padding(.bottom, 2)
                Text(Fmt.bytes(model.totalSize))
                    .font(.system(size: 46, weight: .semibold))
                    .tracking(-0.6)
                    .monospacedDigit()
                Text("Found in \(Fmt.count(found.count, "category", "categories")). Everything you clean goes to the Trash first.")
                    .foregroundStyle(Palette.secondaryText)
                    .padding(.top, 8)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            VStack(alignment: .leading, spacing: 10) {
                StackedBar(segments: found.map { (Double(model.size(of: $0)), $0.tint) }, height: 10)
                HStack(spacing: 18) {
                    ForEach(found) { LegendItem(color: $0.tint, title: $0.title) }
                }
                .font(.callout)
            }
            .frame(maxWidth: .infinity)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Share by category: " + found.map { "\($0.title) \(Fmt.bytes(model.size(of: $0)))" }
                .joined(separator: ", "))
        }
    }

    private var cards: some View {
        let categories = categoriesBySize
        return Grid(horizontalSpacing: 12, verticalSpacing: 12) {
            ForEach(Array(stride(from: 0, to: categories.count, by: 2)), id: \.self) { start in
                GridRow {
                    ForEach(categories[start..<min(start + 2, categories.count)]) { categoryCard($0) }
                }
            }
        }
    }

    private func categoryCard(_ category: CleanupCategory) -> some View {
        let total = model.size(of: category)
        let groups = model.groups(in: category)
        return Card {
            VStack(alignment: .leading, spacing: 18) {
                HStack(alignment: .top, spacing: 12) {
                    IconTile(systemImage: category.icon, color: category.tint)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(category.title).font(.title3.weight(.semibold))
                        Text(category.detail)
                            .font(.callout).foregroundStyle(Palette.secondaryText)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    if total > 0 {
                        CheckBox(state: model.state(of: category), label: "Include \(category.title)") {
                            model.toggle(category)
                        }
                    }
                }
                if category == .aiClutter, let models = groups.first(where: { $0.rule.id == "localModels" }),
                   model.state(of: models) == .off {
                    Label("Local models from Ollama, LM Studio and Hugging Face are not selected.", systemImage: "info.circle")
                        .font(.callout).foregroundStyle(Palette.secondaryText)
                }
                Spacer(minLength: 0)
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    if total > 0 {
                        Text(Fmt.bytes(total)).font(.system(size: 22, weight: .semibold)).monospacedDigit()
                        Text(groups.count > 1
                             ? Fmt.count(groups.count, "group")
                             : Fmt.count(groups.flatMap(\.items).count, "item"))
                            .font(.callout).foregroundStyle(Palette.secondaryText)
                        Spacer()
                        Button { onReview(category) } label: {
                            HStack(spacing: 2) {
                                Text("Review")
                                Image(systemName: "chevron.right").font(.system(size: 10, weight: .semibold))
                            }
                        }
                        .buttonStyle(.link)
                        .accessibilityLabel("Review \(category.title)")
                    } else {
                        Text(model.phase == .intro ? "Not scanned" : "Nothing found")
                            .font(.title3).foregroundStyle(Palette.secondaryText)
                    }
                }
            }
            .frame(maxHeight: .infinity, alignment: .top)
        }
    }
}

/// Groups of one category on the left, items of the chosen group on the right.
private struct CleanupCategoryReview: View {
    @ObservedObject var model: CleanupViewModel
    let category: CleanupCategory
    let tint: Color

    var body: some View {
        let groups = model.groups(in: category)
        Group {
            if groups.isEmpty {
                ContentUnavailableView("Nothing found", systemImage: "checkmark.seal",
                                       description: Text("There’s nothing to be cleaned in \(category.title)."))
            } else {
                let current = groups.first { $0.id == model.reviewGroupID } ?? groups[0]
                HStack(alignment: .top, spacing: 16) {
                    groupList(groups, current: current).frame(width: 320)
                    itemList(current)
                }
                .padding(EdgeInsets(top: 8, leading: 24, bottom: 20, trailing: 24))
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            let selectedGroups = model.selectedGroupCount(in: category)
            ActionFooter(summary: "\(Fmt.bytes(model.size(of: category, selectedOnly: true))) selected in \(Fmt.count(selectedGroups, "group")).",
                         detail: "Items move to the Trash and can be restored.") {
                Button("Clean") { model.requestClean(in: category) }
                    .buttonStyle(.borderedProminent).tint(tint)
                    .disabled(selectedGroups == 0)
            }
        }
        .searchable(text: $model.itemSearch, placement: .toolbar, prompt: "Search")
    }

    private func groupList(_ groups: [JunkGroup], current: JunkGroup) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            VStack(spacing: 0) {
                ForEach(groups) { group in groupRow(group, isCurrent: group.id == current.id) }
            }
            .padding(6)
            .background(Palette.card, in: RoundedRectangle(cornerRadius: 12, style: .continuous))

            let empty = model.emptyRules(in: category)
            if !empty.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Nothing found").font(.subheadline.weight(.semibold))
                    Text(empty.map(\.title).joined(separator: ", ")).font(.callout)
                }
                .foregroundStyle(Palette.secondaryText)
                .padding(.horizontal, 10)
                .padding(.vertical, 4)
            }
        }
    }

    private func groupRow(_ group: JunkGroup, isCurrent: Bool) -> some View {
        HStack(spacing: 10) {
            CheckBox(state: model.state(of: group), label: group.rule.title) { model.toggle(group) }
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 6) {
                    Text(group.rule.title).fontWeight(.semibold)
                    if group.rule.needsAdmin {
                        Image(systemName: "lock")
                            .font(.system(size: 10, weight: .medium))
                            .foregroundStyle(Palette.secondaryText)
                            .help("Requires administrator password")
                            .accessibilityLabel("Requires administrator password")
                    }
                }
                Text(Fmt.count(group.items.count, "item") + (group.rule.autoSelect ? "" : " · Not selected by default"))
                    .font(.subheadline)
                    .foregroundStyle(isCurrent ? Palette.highlightSecondaryText : Palette.secondaryText)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Text(Fmt.bytes(group.total)).monospacedDigit()
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 4)
        .frame(minHeight: 44)
        .background(isCurrent ? Palette.highlight : .clear, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
        .contentShape(Rectangle())
        .onTapGesture { model.reviewGroupID = group.id }
        .accessibilityAddTraits(isCurrent ? [.isButton, .isSelected] : .isButton)
    }

    private func itemList(_ group: JunkGroup) -> some View {
        let items = model.visibleItems(in: group)
        // "~/Library/Caches · …" when every item shares one folder.
        let folders = Set(group.items.map { ($0.url.deletingLastPathComponent().path as NSString).abbreviatingWithTildeInPath })
        return ListBox {
            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 0) {
                    Text(group.rule.title).fontWeight(.semibold)
                    Text(folders.count == 1 ? "\(folders.first!) · \(group.rule.detail)" : group.rule.detail)
                        .font(.subheadline).foregroundStyle(Palette.secondaryText)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                Button(model.state(of: group) == .on ? "Deselect All" : "Select All") { model.toggle(group) }
                    .buttonStyle(.bordered).buttonBorderShape(.capsule).controlSize(.small)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
            .rowSeparator(Palette.separator)

            ListHeader {
                Color.clear.frame(width: 16)
                Text("Name").frame(maxWidth: .infinity, alignment: .leading)
                Text("Size").frame(width: 72, alignment: .trailing)
                Color.clear.frame(width: 28)
            }

            if items.isEmpty {
                Text("No items match “\(model.itemSearch)”.")
                    .foregroundStyle(Palette.secondaryText)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    LazyVStack(spacing: 0) {
                        ForEach(items) { item in
                            FileRow(url: item.url, size: item.size, checked: model.selection.contains(item.url)) {
                                model.toggle(item)
                            }
                        }
                    }
                }
            }
        }
    }
}
