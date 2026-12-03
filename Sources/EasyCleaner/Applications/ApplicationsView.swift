import SwiftUI

struct ApplicationsView: View {
    @ObservedObject var model: ApplicationsViewModel
    let section: ApplicationsViewModel.Section
    private let tint = Palette.accent

    var body: some View {
        Group {
            switch model.phase {
            case .intro:
                ModuleStartView(
                    title: "Take control of your apps",
                    subtitle: "Uninstall apps together with their files, keep them up to date, and clear what removed apps left behind.",
                    action: model.scan
                ) {
                    GroupedBox {
                        FeatureRow(icon: ApplicationsViewModel.Section.uninstaller.icon, title: "Uninstaller",
                                   detail: "Remove apps with their caches, preferences and support files.")
                        FeatureRow(icon: ApplicationsViewModel.Section.updater.icon, color: Palette.green, title: "Updater",
                                   detail: "Find newer versions of App Store apps and apps that use Sparkle.")
                        FeatureRow(icon: ApplicationsViewModel.Section.leftovers.icon, color: Palette.gray, title: "Leftovers",
                                   detail: "Find files left behind by apps you already deleted.")
                        FeatureRow(icon: ApplicationsViewModel.Section.installers.icon, color: Palette.orange, title: "Installers",
                                   detail: "Find disk images and installers in Downloads, Desktop and Documents.", isLast: true)
                    }
                }
            case .scanning:
                ScanningView(tint: tint, title: "Scanning application files...",
                             subtitle: "Looking for applications, updates, and leftovers.", detail: model.scanDetail)
            case .results:
                switch section {
                case .uninstaller: UninstallerPane(model: model, tint: tint)
                case .updater: UpdaterPane(model: model, tint: tint)
                case .leftovers: LeftoversPane(model: model, tint: tint)
                case .installers: InstallersPane(model: model, tint: tint)
                }
            case .working:
                ScanningView(tint: tint, title: model.workingTitle, subtitle: "Moving items to the Trash.")
            case .done:
                CompletionView(tint: tint, failed: model.failed, successTitle: model.doneTitle,
                               summary: model.doneSummary, onDone: model.backToResults)
            }
        }
        .navigationTitle(section.rawValue)
        .navigationSubtitle(subtitle)
        .toolbar {
            if model.phase == .results, section == .uninstaller {
                ToolbarItem { SortMenu(selection: $model.sort) }
            }
            ToolbarItem {
                let scanned = model.phase != .intro
                Button(action: model.scan) { Label(scanned ? "Rescan" : "Scan", systemImage: "arrow.clockwise") }
                    .help(scanned ? "Rescan" : "Scan")
                    .disabled(model.phase == .scanning || model.phase == .working)
            }
        }
    }

    private var subtitle: String {
        if model.phase == .intro { return "Not scanned yet" }
        guard model.phase == .results else { return "" }
        switch section {
        case .uninstaller:
            return "\(Fmt.count(model.apps.count, "app")) · \(Fmt.bytes(model.totalAppsSize))"
        case .updater:
            return model.checkingUpdates ? "Checking for updates…" : "\(Fmt.count(model.updates.count, "update")) available"
        case .leftovers:
            return "\(Fmt.bytes(model.leftovers.reduce(0) { $0 + $1.size })) from \(Fmt.count(model.leftovers.count, "removed app"))"
        case .installers:
            return "\(Fmt.count(model.installers.count, "installer")) · \(Fmt.bytes(model.installers.reduce(0) { $0 + $1.size }))"
        }
    }
}

// MARK: - Uninstaller

private struct UninstallerPane: View {
    @ObservedObject var model: ApplicationsViewModel
    let tint: Color

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            filterBar
                .padding(EdgeInsets(top: 4, leading: 24, bottom: 12, trailing: 24))
            HStack(alignment: .top, spacing: 16) {
                appList
                details.frame(width: 340)
            }
            .padding(EdgeInsets(top: 0, leading: 24, bottom: 20, trailing: 24))
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            let count = model.selectedApps.count
            ActionFooter(summary: count == 0 ? "No apps selected." : "\(Fmt.count(count, "app")) selected, \(Fmt.bytes(model.selectedAppsSize)).",
                         detail: count > 1 ? "The apps and their files move to the Trash." : "The app and its files move to the Trash.") {
                Button("Uninstall", role: .destructive, action: model.uninstall)
                    .buttonStyle(.borderedProminent).tint(Palette.red)
                    .disabled(count == 0)
            }
        }
        .searchable(text: $model.search, placement: .toolbar, prompt: "Search")
    }

    private var filterBar: some View {
        HStack(spacing: 10) {
            Picker("Show", selection: $model.filter) {
                Text("All \(model.count(.all))").tag(ApplicationsViewModel.Filter.all)
                Text("Unused \(model.count(.unused))").tag(ApplicationsViewModel.Filter.unused)
                Text("Selected \(model.count(.selected))").tag(ApplicationsViewModel.Filter.selected)
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .fixedSize()
            .help("Unused apps haven’t been opened for over six months")

            Menu {
                Picker("Store", selection: $model.store) {
                    Text("All").tag(AppStoreSource?.none)
                    ForEach(AppStoreSource.allCases) { Text("\($0.rawValue) (\(model.count($0)))").tag(Optional($0)) }
                }
                .pickerStyle(.inline)
                .labelsHidden()
            } label: {
                Text("Store: \(model.store?.rawValue ?? "All")")
            }
            .fixedSize()

            Menu {
                Picker("Vendor", selection: $model.vendor) {
                    Text("All").tag(AppVendor?.none)
                    ForEach(AppVendor.allCases) { Text("\($0.rawValue) (\(model.count($0)))").tag(Optional($0)) }
                }
                .pickerStyle(.inline)
                .labelsHidden()
            } label: {
                Text("Vendor: \(model.vendor?.rawValue ?? "All")")
            }
            .fixedSize()
        }
    }

    private var appList: some View {
        let apps = model.visibleApps
        return ListBox {
            ListHeader {
                Color.clear.frame(width: 16)
                Text("Name").frame(maxWidth: .infinity, alignment: .leading)
                Text("Last Opened").frame(width: 96, alignment: .leading)
                Text("Size").frame(width: 72, alignment: .trailing)
            }
            if apps.isEmpty {
                Text("No applications match.")
                    .foregroundStyle(Palette.secondaryText)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    LazyVStack(spacing: 0) {
                        ForEach(apps) { appRow($0) }
                    }
                }
            }
        }
    }

    private func appRow(_ app: InstalledApp) -> some View {
        let focused = model.focusedApp == app.url
        let secondary = focused ? Palette.highlightSecondaryText : Palette.secondaryText
        return HStack(spacing: 12) {
            CheckBox(state: model.selectedApps.contains(app.url) ? .on : .off, label: "Select \(app.name)") {
                model.toggleApp(app)
            }
            .disabled(app.isProtected)
            FileIcon(url: app.url, size: 32)
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 6) {
                    Text(app.name).fontWeight(.semibold).lineLimit(1)
                    if app.isUnused {
                        Tag(title: "Unused", background: focused ? Palette.background : Palette.warningFill)
                    }
                }
                Text([app.version.isEmpty ? nil : "Version \(app.version)", app.store.rawValue]
                    .compactMap { $0 }.joined(separator: " · "))
                    .font(.subheadline).foregroundStyle(secondary).lineLimit(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Text(Fmt.relativeDay(app.lastUsed))
                .font(.callout).foregroundStyle(secondary)
                .frame(width: 96, alignment: .leading)
            Text(Fmt.bytes(app.size)).monospacedDigit().frame(width: 72, alignment: .trailing)
        }
        .padding(.horizontal, 14)
        .frame(minHeight: 52)
        .background(focused ? Palette.highlight : .clear)
        .rowSeparator()
        .contentShape(Rectangle())
        .onTapGesture { model.focus(app) }
        .accessibilityAddTraits(focused ? [.isButton, .isSelected] : .isButton)
        .contextMenu { Button("Reveal in Finder") { FS.reveal(app.url) } }
    }

    private var details: some View {
        Group {
            if let url = model.focusedApp, let app = model.apps.first(where: { $0.url == url }) {
                appDetails(app)
            } else {
                Text("Select an application to see all of its related files.")
                    .foregroundStyle(Palette.secondaryText).multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .padding(16)
        .frame(maxHeight: .infinity, alignment: .top)
        .background(Palette.card, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    private func appDetails(_ app: InstalledApp) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 12) {
                FileIcon(url: app.url, size: 56)
                VStack(alignment: .leading, spacing: 0) {
                    Text(app.name).font(.title2.weight(.semibold)).lineLimit(1)
                    Text([app.version.isEmpty ? nil : "Version \(app.version)",
                          app.lastUsed.map { _ in "Last opened \(Fmt.relativeDay(app.lastUsed).lowercased())" }]
                        .compactMap { $0 }.joined(separator: " · "))
                        .font(.callout).foregroundStyle(Palette.secondaryText)
                }
            }
            if app.isProtected {
                Text("This application is protected and cannot be removed.")
                    .font(.callout).foregroundStyle(Palette.secondaryText)
            }
            HStack(alignment: .firstTextBaseline) {
                Text("Total to remove").font(.callout).foregroundStyle(Palette.secondaryText)
                Spacer()
                Text(Fmt.bytes(model.removalSize(of: app))).font(.system(size: 20, weight: .semibold)).monospacedDigit()
            }
            if let files = model.relatedFiles[app.url] {
                let groups = ResourceGroup.allCases.filter { group in files.contains { $0.group == group } }
                let lastFile = files.last { $0.group == groups.last }
                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
                        ForEach(groups) { group in
                            Text(group.rawValue)
                                .font(.subheadline.weight(.semibold)).foregroundStyle(Palette.secondaryText)
                                .padding(.top, 10).padding(.bottom, 2)
                            ForEach(files.filter { $0.group == group }) { file in
                                relatedRow(file, of: app, isLast: file == lastFile)
                            }
                        }
                    }
                    .padding(.horizontal, 12)
                    .background(Palette.background, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                }
            } else {
                ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            Label("If \(app.name) is running, EasyCleaner asks it to quit first.", systemImage: "info.circle")
                .font(.callout).foregroundStyle(Palette.secondaryText)
        }
    }

    private func relatedRow(_ file: RelatedFile, of app: InstalledApp, isLast: Bool) -> some View {
        HStack(spacing: 10) {
            CheckBox(state: model.isFileChecked(file, of: app) ? .on : .off, label: file.url.lastPathComponent) {
                model.toggleFile(file, of: app)
            }
            .disabled(app.isProtected)
            VStack(alignment: .leading, spacing: 0) {
                Text(file.url.lastPathComponent).lineLimit(1).truncationMode(.middle)
                Text((file.url.deletingLastPathComponent().path as NSString).abbreviatingWithTildeInPath)
                    .font(.subheadline).foregroundStyle(Palette.secondaryText)
                    .lineLimit(1).truncationMode(.middle)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Text(Fmt.bytes(file.size)).font(.callout).monospacedDigit()
        }
        .frame(minHeight: 40)
        .rowSeparator(visible: !isLast)
        .contextMenu { Button("Reveal in Finder") { FS.reveal(file.url) } }
    }
}

// MARK: - Updater

private struct UpdaterPane: View {
    @ObservedObject var model: ApplicationsViewModel
    let tint: Color

    var body: some View {
        if model.checkingUpdates {
            ScanningView(tint: tint, title: "Looking for app updates...",
                         subtitle: "Checking your apps for newer and more reliable versions.")
        } else if model.updates.isEmpty {
            ContentUnavailableView {
                Label("You’re up to date!", systemImage: "checkmark.seal")
            } description: {
                Text("There are no items to update. Apps from the App Store and apps using Sparkle are checked.")
            } actions: {
                Button("Check Again", action: model.checkUpdates).buttonBorderShape(.capsule)
            }
        } else {
            ListBox {
                ListHeader {
                    Text("Name").frame(maxWidth: .infinity, alignment: .leading)
                }
                ScrollView {
                    LazyVStack(spacing: 0) {
                        ForEach(model.updates) { update in
                            HStack(alignment: .top, spacing: 12) {
                                FileIcon(url: update.app.url, size: 40)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(update.app.name).fontWeight(.semibold)
                                    Text("Version \(update.app.version) → \(update.newVersion) · \(update.sourceName)")
                                        .font(.callout).foregroundStyle(Palette.secondaryText)
                                    if let notes = update.releaseNotes {
                                        Text(notes).font(.subheadline).foregroundStyle(Palette.secondaryText).lineLimit(3)
                                    }
                                }
                                .frame(maxWidth: .infinity, alignment: .leading)
                                Button("Update") { UpdateChecker.open(update) }
                                    .buttonStyle(.bordered).buttonBorderShape(.capsule)
                            }
                            .padding(.horizontal, 14)
                            .padding(.vertical, 10)
                            .rowSeparator()
                        }
                    }
                }
            }
            .padding(EdgeInsets(top: 4, leading: 24, bottom: 20, trailing: 24))
        }
    }
}

// MARK: - Leftovers

private struct LeftoversPane: View {
    @ObservedObject var model: ApplicationsViewModel
    let tint: Color

    var body: some View {
        Group {
            if model.leftovers.isEmpty {
                ContentUnavailableView("No leftovers found", systemImage: "sparkles",
                                       description: Text("Files left behind by previously uninstalled applications appear here."))
            } else {
                ListBox {
                    ListHeader {
                        Text("App").frame(maxWidth: .infinity, alignment: .leading)
                        Text("Size")
                    }
                    ScrollView {
                        LazyVStack(spacing: 0) {
                            ForEach(model.leftovers) { leftover in
                                DisclosureGroup {
                                    ForEach(leftover.files) { file in
                                        FileRow(url: file.url, size: file.size, checked: model.selectedLeftovers.contains(file.url)) {
                                            model.toggle(file.url, in: &model.selectedLeftovers)
                                        }
                                    }
                                } label: {
                                    HStack(spacing: 10) {
                                        CheckBox(state: model.leftoverState(leftover), label: leftover.bundleID) {
                                            model.toggleLeftover(leftover)
                                        }
                                        Image(systemName: "app.dashed").foregroundStyle(tint)
                                        Text(leftover.bundleID).lineLimit(1).truncationMode(.middle)
                                            .frame(maxWidth: .infinity, alignment: .leading)
                                        Text(Fmt.bytes(leftover.size)).monospacedDigit()
                                    }
                                    .frame(minHeight: 44)
                                }
                                .padding(.horizontal, 14)
                                .rowSeparator()
                            }
                        }
                    }
                }
                .padding(EdgeInsets(top: 4, leading: 24, bottom: 20, trailing: 24))
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            ActionFooter(summary: "\(Fmt.bytes(model.selectedLeftoversSize)) selected.",
                         detail: "Preference and configuration files of apps you already removed.") {
                Button("Remove", action: model.removeLeftovers)
                    .buttonStyle(.borderedProminent).tint(tint)
                    .disabled(model.selectedLeftovers.isEmpty)
            }
        }
    }
}

// MARK: - Installers

private struct InstallersPane: View {
    @ObservedObject var model: ApplicationsViewModel
    let tint: Color

    var body: some View {
        Group {
            if model.installers.isEmpty {
                ContentUnavailableView("No installation files", systemImage: "shippingbox",
                                       description: Text("DMG and PKG files in Downloads, Desktop and Documents appear here."))
            } else {
                ListBox {
                    ListHeader {
                        Color.clear.frame(width: 16)
                        Text("Name").frame(maxWidth: .infinity, alignment: .leading)
                        Text("Size").frame(width: 72, alignment: .trailing)
                        Color.clear.frame(width: 28)
                    }
                    ScrollView {
                        LazyVStack(spacing: 0) {
                            ForEach(model.installers) { item in
                                FileRow(url: item.url, size: item.size, checked: model.selectedInstallers.contains(item.url),
                                        subtitle: FS.modificationDate(item.url).map { "Modified \(Fmt.date.string(from: $0))" }) {
                                    model.toggle(item.url, in: &model.selectedInstallers)
                                }
                            }
                        }
                    }
                }
                .padding(EdgeInsets(top: 4, leading: 24, bottom: 20, trailing: 24))
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            ActionFooter(summary: "\(Fmt.bytes(model.selectedInstallersSize)) selected.",
                         detail: "Remove disk images and installers you no longer need.") {
                Button("Remove", action: model.removeInstallers)
                    .buttonStyle(.borderedProminent).tint(tint)
                    .disabled(model.selectedInstallers.isEmpty)
            }
        }
    }
}
