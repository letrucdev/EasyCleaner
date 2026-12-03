import SwiftUI

extension MaintenanceTask {
    var tint: Color {
        switch self {
        case .freeUpRAM: Palette.teal
        case .thinSnapshots, .periodicScripts: Palette.graphite
        case .flushDNS, .speedUpMail: Palette.accent
        case .reindexSpotlight: Palette.purple
        case .repairPermissions: Palette.orange
        }
    }
}

struct PerformanceView: View {
    @ObservedObject var model: PerformanceViewModel
    let section: PerformanceViewModel.Section
    private let tint = Palette.accent

    var body: some View {
        Group {
            switch (section, model.phase) {
            case (.maintenance, _): maintenance
            case (_, .intro): itemsStart
            case (_, .scanning):
                ScanningView(tint: tint, title: "Examining your system...",
                             subtitle: "Looking for login items and background items.")
            case (.loginItems, .results): loginItems
            case (.backgroundItems, .results): backgroundItems
            }
        }
        .navigationTitle(section.rawValue)
        .navigationSubtitle(subtitle)
        .toolbar {
            if section != .maintenance {
                ToolbarItem {
                    let scanned = model.phase != .intro
                    Button(action: model.scan) { Label(scanned ? "Rescan" : "Scan", systemImage: "arrow.clockwise") }
                        .help(scanned ? "Rescan" : "Scan")
                        .disabled(model.phase == .scanning)
                }
            }
        }
        .onAppear(perform: model.startMonitoring)
        .onDisappear(perform: model.stopMonitoring)
        .alert(model.message ?? "", isPresented: Binding(get: { model.message != nil }, set: { if !$0 { model.message = nil } })) {
            Button("OK") {}
        }
    }

    private var subtitle: String {
        switch section {
        case .maintenance: "Routine jobs that keep your Mac responsive"
        case .loginItems: "Apps that open when you log in"
        case .backgroundItems: "Agents and daemons that run in the background"
        }
    }

    /// Login and background items before they are loaded.
    private var itemsStart: some View {
        ModuleStartView(
            title: "Control what runs on your Mac",
            subtitle: "See the apps that open when you log in and the agents and daemons running in the background, then remove the ones you don’t need.",
            footerDetail: "Reading login items may ask for permission to use System Events.",
            action: model.scan
        ) {
            GroupedBox {
                FeatureRow(icon: PerformanceViewModel.Section.loginItems.icon, title: "Login Items",
                           detail: "Apps that open automatically when you log in.")
                FeatureRow(icon: PerformanceViewModel.Section.backgroundItems.icon, color: Palette.graphite,
                           title: "Background Items",
                           detail: "Launch agents and daemons, including broken ones left by removed apps.", isLast: true)
            }
        }
    }

    // MARK: Maintenance

    private var maintenance: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 12) {
                    memoryCard
                    diskCard
                }
                .fixedSize(horizontal: false, vertical: true)

                SectionTitle(title: "Tasks")
                GroupedBox {
                    ForEach(model.tasks) { task in taskRow(task, isLast: task == model.tasks.last) }
                }
            }
            .padding(EdgeInsets(top: 4, leading: 24, bottom: 20, trailing: 24))
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            let needsPassword = model.selectedTasks.contains { $0.adminCommand != nil }
            ActionFooter(summary: "\(Fmt.count(model.selectedTasks.count, "task")) selected.",
                         detail: needsPassword ? "You’ll enter your password once for all of them." : "No password needed.") {
                Button(model.isRunning ? "Running…" : "Run", action: model.runTasks)
                    .buttonStyle(.borderedProminent).tint(tint)
                    .disabled(model.isRunning || model.selectedTasks.isEmpty)
            }
        }
    }

    private var memoryCard: some View {
        Card {
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 8) {
                    Image(systemName: "memorychip").foregroundStyle(tint)
                    Text("Memory").fontWeight(.semibold).frame(maxWidth: .infinity, alignment: .leading)
                    HStack(spacing: 6) {
                        Circle().fill(Palette.green).frame(width: 7, height: 7)
                        Text("Updates every 2 s")
                    }
                    .font(.subheadline)
                    .foregroundStyle(Palette.secondaryText)
                }
                if let memory = model.memory {
                    bigFigure(Fmt.bytes(memory.used), "used of \(Fmt.bytes(memory.total))")
                    CapacityBar(fraction: memory.usedFraction)
                        .padding(.top, 12)
                        .accessibilityLabel("Memory used: \(Int(memory.usedFraction * 100)) percent")
                    Text("\(Fmt.bytes(max(memory.total - memory.used, 0))) available. Free Up RAM below clears inactive memory.")
                        .font(.callout).foregroundStyle(Palette.secondaryText)
                        .padding(.top, 8)
                }
            }
            .frame(maxHeight: .infinity, alignment: .top)
        }
    }

    private var diskCard: some View {
        Card {
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 8) {
                    Image(systemName: "internaldrive").foregroundStyle(tint)
                    Text("Startup Disk").fontWeight(.semibold).frame(maxWidth: .infinity, alignment: .leading)
                    if let volume = model.volume {
                        Text(volume.name).font(.subheadline).foregroundStyle(Palette.secondaryText)
                    }
                }
                if let volume = model.volume {
                    let used = max(volume.used - volume.purgeable, 0)
                    bigFigure(Fmt.bytes(volume.available), "available of \(Fmt.bytes(volume.total))")
                    StackedBar(segments: [(Double(used), Palette.gray), (Double(volume.purgeable), Palette.teal),
                                          (Double(volume.available), Palette.track)])
                        .padding(.top, 12)
                        .accessibilityHidden(true)
                    HStack(spacing: 16) {
                        LegendItem(color: Palette.gray, title: "Used \(Fmt.bytes(used))")
                        LegendItem(color: Palette.teal, title: "Purgeable \(Fmt.bytes(volume.purgeable))")
                        LegendItem(color: Palette.free, title: "Free \(Fmt.bytes(volume.available))")
                    }
                    .font(.callout)
                    .foregroundStyle(Palette.secondaryText)
                    .padding(.top, 8)
                }
            }
            .frame(maxHeight: .infinity, alignment: .top)
        }
    }

    /// "15.03 GB used of 19.33 GB" with the figure set large.
    private func bigFigure(_ value: String, _ caption: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 4) {
            Text(value).font(.system(size: 28, weight: .semibold)).tracking(-0.3)
            Text(caption).foregroundStyle(Palette.secondaryText)
        }
        .monospacedDigit()
        .padding(.top, 14)
    }

    private func taskRow(_ task: MaintenanceTask, isLast: Bool) -> some View {
        HStack(spacing: 12) {
            CheckBox(state: model.selectedTasks.contains(task) ? .on : .off, label: task.title) {
                model.toggle(task, in: &model.selectedTasks)
            }
            .disabled(model.isRunning)
            IconTile(systemImage: task.icon, color: task.tint, size: 30)
            VStack(alignment: .leading, spacing: 0) {
                Text(task.title).fontWeight(.semibold)
                Text(task.detail).font(.callout).foregroundStyle(Palette.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if let status = model.taskStatus[task] {
                statusView(status)
            } else {
                Label(task.adminCommand != nil ? "Password" : "Full Disk Access",
                      systemImage: task.adminCommand != nil ? "lock" : "lock.shield")
                    .font(.subheadline)
                    .foregroundStyle(Palette.secondaryText)
            }
        }
        .padding(.vertical, 8)
        .frame(minHeight: 56)
        .rowSeparator(Palette.separator, visible: !isLast)
    }

    @ViewBuilder
    private func statusView(_ status: MaintenanceRunner.Status) -> some View {
        switch status {
        case .pending: Image(systemName: "clock").foregroundStyle(Palette.secondaryText).help("Waiting")
        case .running: ProgressView().controlSize(.small)
        case .done: Image(systemName: "checkmark.circle.fill").foregroundStyle(Palette.green).help("Done")
        case .failed(let reason): Image(systemName: "xmark.octagon.fill").foregroundStyle(Palette.red).help(reason)
        }
    }

    // MARK: Login Items

    private var loginItems: some View {
        Group {
            if model.loginItems.isEmpty {
                ContentUnavailableView("There are no items to fix.", systemImage: "power",
                                       description: Text("Apps registered via System Settings › General › Login Items › Open at Login appear here."))
            } else {
                ScrollView {
                    GroupedBox {
                        ForEach(model.loginItems) { item in
                            HStack(spacing: 12) {
                                CheckBox(state: model.selectedLoginItems.contains(item) ? .on : .off, label: item.name) {
                                    model.toggle(item, in: &model.selectedLoginItems)
                                }
                                FileIcon(url: item.url, size: 30)
                                VStack(alignment: .leading, spacing: 0) {
                                    Text(item.name).fontWeight(.semibold)
                                    Text((item.path as NSString).abbreviatingWithTildeInPath)
                                        .font(.callout).foregroundStyle(Palette.secondaryText)
                                        .lineLimit(1).truncationMode(.middle)
                                }
                                .frame(maxWidth: .infinity, alignment: .leading)
                            }
                            .frame(minHeight: 56)
                            .rowSeparator(Palette.separator, visible: item != model.loginItems.last)
                        }
                    }
                    .padding(EdgeInsets(top: 4, leading: 24, bottom: 20, trailing: 24))
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            ActionFooter(summary: "\(Fmt.count(model.selectedLoginItems.count, "login item")) selected.",
                         detail: "Removed apps stop opening when you log in.") {
                Button("Remove", role: .destructive, action: model.removeLoginItems)
                    .buttonStyle(.borderedProminent).tint(Palette.red)
                    .disabled(model.selectedLoginItems.isEmpty)
            }
        }
    }

    // MARK: Background Items

    private var backgroundItems: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                ForEach(LaunchItem.Domain.allCases, id: \.self) { domain in
                    let items = model.launchItems.filter { $0.domain == domain }
                    if !items.isEmpty {
                        SectionTitle(title: domain.title, isFirst: domain == firstDomain)
                        GroupedBox {
                            ForEach(items) { item in launchRow(item, isLast: item == items.last) }
                        }
                    }
                }
            }
            .padding(EdgeInsets(top: 4, leading: 24, bottom: 20, trailing: 24))
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            ActionFooter(summary: "\(Fmt.count(model.selectedLaunchItems.count, "background item")) selected.",
                         detail: "Each one is stopped, then its file moves to the Trash.") {
                Button("Remove", role: .destructive, action: model.removeLaunchItems)
                    .buttonStyle(.borderedProminent).tint(Palette.red)
                    .disabled(model.selectedLaunchItems.isEmpty)
            }
        }
    }

    private var firstDomain: LaunchItem.Domain? {
        LaunchItem.Domain.allCases.first { domain in model.launchItems.contains { $0.domain == domain } }
    }

    private func launchRow(_ item: LaunchItem, isLast: Bool) -> some View {
        HStack(spacing: 12) {
            CheckBox(state: model.selectedLaunchItems.contains(item) ? .on : .off, label: item.label) {
                model.toggle(item, in: &model.selectedLaunchItems)
            }
            FileIcon(url: item.ownerApp ?? item.plist, size: 30)
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 6) {
                    Text(item.label).fontWeight(.semibold).lineLimit(1)
                    if item.isBroken {
                        Tag(title: "Broken", foreground: Palette.red, background: Palette.red.opacity(0.12))
                    } else if item.isLoaded {
                        Tag(title: "Running", foreground: Palette.green, background: Palette.green.opacity(0.14))
                    }
                }
                Text(item.program ?? item.plist.path)
                    .font(.callout).foregroundStyle(Palette.secondaryText)
                    .lineLimit(1).truncationMode(.middle)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .frame(minHeight: 56)
        .rowSeparator(Palette.separator, visible: !isLast)
        .contextMenu { Button("Reveal in Finder") { FS.reveal(item.plist) } }
    }
}
