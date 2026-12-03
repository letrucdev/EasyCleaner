import AppKit
import SwiftUI

enum CheckState {
    case on, off, mixed

    init(selected: Int, total: Int) {
        if selected == 0 { self = .off } else if selected >= total { self = .on } else { self = .mixed }
    }

    fileprivate var controlState: NSControl.StateValue {
        switch self {
        case .on: .on
        case .off: .off
        case .mixed: .mixed
        }
    }
}

/// Native AppKit checkbox; unlike SwiftUI's `Toggle`, it can show the mixed state.
struct CheckBox: NSViewRepresentable {
    let state: CheckState
    var label: String? = nil
    let action: () -> Void

    func makeNSView(context: Context) -> NSButton {
        let button = NSButton(checkboxWithTitle: "", target: context.coordinator,
                              action: #selector(Coordinator.clicked(_:)))
        button.allowsMixedState = true
        button.setContentHuggingPriority(.required, for: .horizontal)
        button.setContentHuggingPriority(.required, for: .vertical)
        return button
    }

    func updateNSView(_ button: NSButton, context: Context) {
        context.coordinator.parent = self
        button.state = state.controlState
        button.isEnabled = context.environment.isEnabled
        button.setAccessibilityLabel(label)
    }

    func makeCoordinator() -> Coordinator { Coordinator(parent: self) }

    final class Coordinator: NSObject {
        var parent: CheckBox

        init(parent: CheckBox) { self.parent = parent }

        @objc func clicked(_ sender: NSButton) {
            // The model owns the state: undo AppKit's own cycling and let SwiftUI push the new value.
            sender.state = parent.state.controlState
            parent.action()
        }
    }
}

struct FileIcon: View {
    let url: URL
    var size: CGFloat = 20

    var body: some View {
        Image(nsImage: NSWorkspace.shared.icon(forFile: url.path))
            .resizable()
            .frame(width: size, height: size)
    }
}

/// White glyph on a colored rounded square, used for categories and tasks.
struct IconTile: View {
    let systemImage: String
    let color: Color
    var size: CGFloat = 38

    var body: some View {
        Image(systemName: systemImage)
            .font(.system(size: size * 0.48, weight: .medium))
            .foregroundStyle(.white)
            .frame(width: size, height: size)
            .background(color, in: RoundedRectangle(cornerRadius: size * 0.24, style: .continuous))
            .accessibilityHidden(true)
    }
}

/// Small capsule label, e.g. "Unused" or "Broken".
struct Tag: View {
    let title: String
    var foreground = Palette.warningText
    var background = Palette.warningFill

    var body: some View {
        Text(title)
            .font(.system(size: 10, weight: .semibold))
            .foregroundStyle(foreground)
            .padding(.horizontal, 6)
            .padding(.vertical, 1)
            .background(background, in: Capsule())
    }
}

/// Bar split into proportional segments with 2 pt gaps.
struct StackedBar: View {
    let segments: [(value: Double, color: Color)]
    var height: CGFloat = 8

    var body: some View {
        GeometryReader { geo in
            let visible = segments.filter { $0.value > 0 }
            let total = max(visible.reduce(0) { $0 + $1.value }, 1)
            let width = geo.size.width - CGFloat(max(visible.count - 1, 0)) * 2
            HStack(spacing: 2) {
                ForEach(visible.indices, id: \.self) { index in
                    visible[index].color.frame(width: max(width * visible[index].value / total, 3))
                }
            }
        }
        .frame(height: height)
        .clipShape(Capsule())
    }
}

/// Filled portion of a track, e.g. memory or disk in use.
struct CapacityBar: View {
    let fraction: Double
    var color = Palette.accent
    var track = Palette.track
    var height: CGFloat = 8

    var body: some View {
        track
            .overlay(alignment: .leading) {
                GeometryReader { geo in
                    color.frame(width: geo.size.width * min(max(fraction, 0), 1))
                }
            }
            .frame(height: height)
            .clipShape(Capsule())
    }
}

struct LegendItem: View {
    let color: Color
    let title: String

    var body: some View {
        HStack(spacing: 6) {
            Circle().fill(color).frame(width: 8, height: 8)
            Text(title)
        }
    }
}

extension View {
    /// Hairline under a row, as between the rows of the design's lists.
    func rowSeparator(_ color: Color = Palette.rowSeparator, visible: Bool = true) -> some View {
        overlay(alignment: .bottom) {
            if visible { color.frame(height: 1) }
        }
    }
}

/// Bordered box holding a table: a `ListHeader` followed by rows.
struct ListBox<Content: View>: View {
    var cornerRadius: CGFloat = 12
    @ViewBuilder let content: Content

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        VStack(spacing: 0) { content }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .clipShape(shape)
            .overlay(shape.strokeBorder(Palette.separator))
    }
}

/// Column titles at the top of a `ListBox`.
struct ListHeader<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        HStack(spacing: 10) { content }
            .fixedSize(horizontal: false, vertical: true)
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(Palette.secondaryText)
            .padding(.horizontal, 14)
            .padding(.vertical, 6)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Palette.listHeader)
            .rowSeparator(Palette.separator)
    }
}

/// Rows on a gray rounded background, separated by hairlines (tasks, login items).
struct GroupedBox<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        VStack(spacing: 0) { content }
            .padding(.horizontal, 16)
            .background(Palette.card, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }
}

/// Bottom bar of a results screen: a bold summary, a short explanation, then the actions.
struct ActionFooter<Actions: View>: View {
    let summary: String
    let detail: String
    @ViewBuilder let actions: Actions

    var body: some View {
        HStack(spacing: 12) {
            Text("\(Text(summary).fontWeight(.semibold).foregroundStyle(.primary)) \(detail)")
                .font(.callout)
                .foregroundStyle(Palette.secondaryText)
                .frame(maxWidth: .infinity, alignment: .leading)
            actions
        }
        .controlSize(.large)
        .buttonBorderShape(.capsule)
        .padding(EdgeInsets(top: 12, leading: 24, bottom: 12, trailing: 12))
        .background(Palette.background)
        .overlay(alignment: .top) { Palette.separator.frame(height: 1) }
    }
}

/// "Sort by …" pull-down for toolbars.
struct SortMenu<Value: CaseIterable & Hashable & RawRepresentable>: View
where Value.RawValue == String, Value.AllCases: RandomAccessCollection {
    @Binding var selection: Value

    var body: some View {
        Menu {
            Picker("Sort by", selection: $selection) {
                ForEach(Value.allCases, id: \.self) { Text($0.rawValue).tag($0) }
            }
            .pickerStyle(.inline)
            .labelsHidden()
        } label: {
            Text("Sort by \(selection.rawValue)")
        }
        .fixedSize()
    }
}

/// Screen shown before a module's first scan: what the scan covers, with Scan in the footer.
struct ModuleStartView<Content: View>: View {
    let title: String
    let subtitle: String
    var showsDiskAccessBanner = false
    var footerDetail = "Nothing is removed until you review the results."
    let action: () -> Void
    @ViewBuilder let content: Content

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                if showsDiskAccessBanner { FullDiskAccessBanner() }
                VStack(alignment: .leading, spacing: 8) {
                    Text(title).font(.system(size: 34, weight: .semibold)).tracking(-0.4)
                    Text(subtitle)
                        .foregroundStyle(Palette.secondaryText)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: 620, alignment: .leading)
                .padding(.top, 28)
                .padding(.bottom, 24)
                content
            }
            .padding(EdgeInsets(top: 4, leading: 24, bottom: 24, trailing: 24))
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            ActionFooter(summary: "Ready to scan.", detail: footerDetail) {
                Button("Scan", action: action)
                    .buttonStyle(.borderedProminent).tint(Palette.accent)
                    .keyboardShortcut(.defaultAction)
            }
        }
    }
}

/// A row of a `GroupedBox` describing something a module checks.
struct FeatureRow: View {
    var icon: String? = nil
    var color = Palette.accent
    let title: String
    let detail: String
    var isLast = false

    var body: some View {
        HStack(spacing: 12) {
            if let icon { IconTile(systemImage: icon, color: color, size: 30) }
            VStack(alignment: .leading, spacing: 0) {
                Text(title).fontWeight(.semibold)
                Text(detail).font(.callout).foregroundStyle(Palette.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.vertical, 8)
        .frame(minHeight: 56)
        .rowSeparator(Palette.separator, visible: !isLast)
    }
}

/// Title above a `GroupedBox`, e.g. "Tasks".
struct SectionTitle: View {
    let title: String
    var isFirst = false

    var body: some View {
        Text(title)
            .fontWeight(.semibold)
            .padding(EdgeInsets(top: isFirst ? 0 : 24, leading: 4, bottom: 8, trailing: 0))
    }
}

struct ScanningView: View {
    let tint: Color
    let title: String
    let subtitle: String
    var detail: String = ""
    var progress: Double? = nil
    var onStop: (() -> Void)? = nil

    var body: some View {
        VStack(spacing: 20) {
            Spacer()
            ZStack {
                Circle().stroke(Palette.track, lineWidth: 10)
                if let progress {
                    Circle().trim(from: 0, to: progress)
                        .stroke(tint, style: StrokeStyle(lineWidth: 10, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                        .animation(.easeOut, value: progress)
                    Text("\(Int(progress * 100))%").font(.title2.monospacedDigit().weight(.semibold))
                } else {
                    ProgressView().controlSize(.large)
                }
            }
            .frame(width: 140, height: 140)
            Text(title).font(.title.weight(.semibold))
            Text(subtitle).foregroundStyle(Palette.secondaryText)
            Text(detail).font(.callout.monospaced()).foregroundStyle(Palette.secondaryText)
                .lineLimit(1).truncationMode(.middle).frame(maxWidth: 520)
            Spacer()
            if let onStop {
                Button("Stop", action: onStop).controlSize(.large).buttonBorderShape(.capsule).padding(.bottom, 30)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

struct CompletionView: View {
    let tint: Color
    let failed: [URL]
    let successTitle: String
    let summary: String
    var failureTitle = "Some items were not removed"
    var failureDescription = "Please make sure you quit all of the related applications and try again."
    let onDone: () -> Void

    var body: some View {
        VStack(spacing: 16) {
            Spacer()
            Image(systemName: failed.isEmpty ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                .font(.system(size: 90))
                .foregroundStyle(failed.isEmpty ? tint : Palette.orange)
            Text(failed.isEmpty ? successTitle : failureTitle).font(.largeTitle.weight(.bold))
            Text(summary).font(.title3).foregroundStyle(Palette.secondaryText)
            if !failed.isEmpty {
                Text(failureDescription).foregroundStyle(Palette.secondaryText)
                ListBox {
                    ScrollView {
                        LazyVStack(spacing: 0) {
                            ForEach(failed, id: \.self) { url in
                                HStack {
                                    FileIcon(url: url, size: 16)
                                    Text(url.path).font(.callout).lineLimit(1).truncationMode(.middle)
                                }
                                .padding(.horizontal, 14)
                                .frame(maxWidth: .infinity, minHeight: 32, alignment: .leading)
                                .rowSeparator()
                            }
                        }
                    }
                }
                .frame(maxWidth: 600, maxHeight: 200)
            }
            Spacer()
            Button("Done", action: onDone)
                .buttonStyle(.borderedProminent).tint(tint).controlSize(.large).buttonBorderShape(.capsule)
                .keyboardShortcut(.defaultAction)
                .padding(.bottom, 30)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

@MainActor
final class PermissionsModel: ObservableObject {
    static let shared = PermissionsModel()
    @Published var hasFullDiskAccess = Permissions.hasFullDiskAccess
    func recheck() { hasFullDiskAccess = Permissions.hasFullDiskAccess }
}

struct FullDiskAccessBanner: View {
    @ObservedObject private var permissions = PermissionsModel.shared

    var body: some View {
        if !permissions.hasFullDiskAccess {
            HStack(spacing: 12) {
                IconTile(systemImage: "checkmark.shield", color: Palette.accent, size: 28)
                VStack(alignment: .leading, spacing: 0) {
                    Text("Allow Full Disk Access").fontWeight(.semibold)
                    Text("EasyCleaner needs it to scan Mail attachments, iOS backups and app containers.")
                        .font(.callout).foregroundStyle(Palette.secondaryText)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                Button("Open System Settings", action: Permissions.openFullDiskAccessSettings)
                    .buttonStyle(.bordered).buttonBorderShape(.capsule)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
            .background(Palette.card, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            // Picks up the change when the user comes back from System Settings.
            .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
                permissions.recheck()
            }
        }
    }
}

struct Card<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        content
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Palette.card, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }
}

/// A file or folder in a `ListBox`: checkbox, name over its path, size, and a Reveal in Finder button.
struct FileRow: View {
    let url: URL
    let size: Int64
    let checked: Bool
    var subtitle: String? = nil
    let toggle: () -> Void

    var body: some View {
        HStack(spacing: 10) {
            CheckBox(state: checked ? .on : .off, label: "Select \(url.lastPathComponent)", action: toggle)
            Image(systemName: FS.isDirectory(url) ? "folder" : "doc")
                .foregroundStyle(Palette.accent)
                .frame(width: 16)
            VStack(alignment: .leading, spacing: 0) {
                Text(url.lastPathComponent).lineLimit(1).truncationMode(.middle)
                Text(subtitle ?? (url.path as NSString).abbreviatingWithTildeInPath)
                    .font(.subheadline).foregroundStyle(Palette.secondaryText)
                    .lineLimit(1).truncationMode(.middle)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Text(Fmt.bytes(size)).monospacedDigit().frame(width: 72, alignment: .trailing)
            Button { FS.reveal(url) } label: {
                Image(systemName: "arrow.right.circle").frame(width: 28, height: 28).contentShape(Circle())
            }
            .buttonStyle(.borderless)
            .foregroundStyle(Palette.secondaryText)
            .help("Reveal in Finder")
            .accessibilityLabel("Reveal \(url.lastPathComponent) in Finder")
        }
        .padding(.horizontal, 14)
        .frame(minHeight: 44)
        .rowSeparator()
        .contentShape(Rectangle())
        .contextMenu {
            Button("Reveal in Finder") { FS.reveal(url) }
        }
    }
}
