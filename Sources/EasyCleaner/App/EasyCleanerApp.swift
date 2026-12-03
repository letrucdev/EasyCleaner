import AppKit
import SwiftUI

enum Module: String, CaseIterable, Identifiable {
    case cleanup, performance, applications, spaceLens

    var id: String { rawValue }

    var title: String {
        switch self {
        case .cleanup: "Cleanup"
        case .performance: "Performance"
        case .applications: "Applications"
        case .spaceLens: "Space Lens"
        }
    }

    var icon: String {
        switch self {
        case .cleanup: "sparkles"
        case .performance: "speedometer"
        case .applications: "square.grid.2x2"
        case .spaceLens: "circle.hexagongrid.circle"
        }
    }
}

/// A sidebar entry: a module, optionally narrowed to one of its sections.
enum Destination: Hashable {
    case cleanup(CleanupCategory?)
    case performance(PerformanceViewModel.Section)
    case applications(ApplicationsViewModel.Section)
    case spaceLens

    var module: Module {
        switch self {
        case .cleanup: .cleanup
        case .performance: .performance
        case .applications: .applications
        case .spaceLens: .spaceLens
        }
    }
}

/// Holds navigation state. SwiftUI's `@State` is a macro in the macOS 27 SDK whose plugin ships
/// only with Xcode, so view-local state lives in observable objects instead.
@MainActor
final class AppRouter: ObservableObject {
    @Published var destination: Destination? = .cleanup(nil)
}

@main
struct EasyCleanerApp: App {
    init() {
        // Lets `swift run` show a regular app window and Dock icon.
        NSApplication.shared.setActivationPolicy(.regular)
    }

    var body: some Scene {
        WindowGroup("EasyCleaner") {
            ContentView()
                .frame(minWidth: 1080, minHeight: 700)
                .onAppear { NSApplication.shared.activate(ignoringOtherApps: true) }
        }
        .windowToolbarStyle(.unified)
        .commands { SidebarCommands() }
    }
}

struct ContentView: View {
    @StateObject private var router = AppRouter()
    @StateObject private var cleanup = CleanupViewModel()
    @StateObject private var performance = PerformanceViewModel()
    @StateObject private var applications = ApplicationsViewModel()
    @StateObject private var spaceLens = SpaceLensViewModel()

    var body: some View {
        NavigationSplitView {
            Sidebar(router: router, cleanup: cleanup, performance: performance, applications: applications)
                .navigationSplitViewColumnWidth(min: 210, ideal: 232)
        } detail: {
            Group {
                switch router.destination ?? .cleanup(nil) {
                case .cleanup(let category):
                    CleanupView(model: cleanup, focus: category) { router.destination = .cleanup($0) }
                case .performance(let section):
                    PerformanceView(model: performance, section: section)
                case .applications(let section):
                    ApplicationsView(model: applications, section: section)
                case .spaceLens:
                    SpaceLensView(model: spaceLens)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Palette.background)
        }
    }
}

private struct Sidebar: View {
    @ObservedObject var router: AppRouter
    @ObservedObject var cleanup: CleanupViewModel
    @ObservedObject var performance: PerformanceViewModel
    @ObservedObject var applications: ApplicationsViewModel

    var body: some View {
        List(selection: $router.destination) {
            Section("Cleanup") {
                row("Junk Cleanup", Module.cleanup.icon, .cleanup(nil), badge: cleanupBadge(nil))
                ForEach(CleanupCategory.allCases) { category in
                    row(category.title, category.icon, .cleanup(category), badge: cleanupBadge(category))
                }
            }
            Section("Performance") {
                ForEach(PerformanceViewModel.Section.allCases) { section in
                    row(section.rawValue, section.icon, .performance(section), badge: performance.badge(for: section))
                }
            }
            Section("Applications") {
                ForEach(ApplicationsViewModel.Section.allCases) { section in
                    row(section.rawValue, section.icon, .applications(section), badge: applications.badge(for: section))
                }
            }
            Section("Files") {
                row("Space Lens", Module.spaceLens.icon, .spaceLens)
            }
        }
        .listStyle(.sidebar)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if let volume = performance.volume { DiskSummary(volume: volume) }
        }
    }

    private func cleanupBadge(_ category: CleanupCategory?) -> String? {
        guard cleanup.phase == .results else { return nil }
        let size = category.map { cleanup.size(of: $0) } ?? cleanup.totalSize
        return size > 0 ? Fmt.bytes(size) : nil
    }

    /// Sidebar icons take the accent color and turn white on the selected row.
    private func row(_ title: String, _ icon: String, _ destination: Destination, badge: String? = nil) -> some View {
        Label(title, systemImage: icon)
            .badge(badge.map { Text($0).monospacedDigit() })
            .tag(destination)
    }
}

/// Startup disk usage pinned to the bottom of the sidebar.
private struct DiskSummary: View {
    let volume: VolumeStats

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Label {
                Text(volume.name).fontWeight(.semibold)
            } icon: {
                Image(systemName: "internaldrive").foregroundStyle(Palette.secondaryText)
            }
            CapacityBar(fraction: Double(volume.used) / Double(max(volume.total, 1)), color: Palette.gray, height: 6)
                .padding(.top, 8)
                .padding(.bottom, 6)
            Text("\(Fmt.bytes(volume.available)) available of \(Fmt.bytes(volume.total))")
                .font(.subheadline)
                .foregroundStyle(Palette.secondaryText)
        }
        .padding(EdgeInsets(top: 12, leading: 20, bottom: 14, trailing: 20))
        .accessibilityElement(children: .combine)
    }
}
