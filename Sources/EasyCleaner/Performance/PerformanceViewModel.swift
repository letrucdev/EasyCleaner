import Foundation

@MainActor
final class PerformanceViewModel: ObservableObject {
    enum Phase { case intro, scanning, results }
    enum Section: String, CaseIterable, Identifiable {
        case maintenance = "Maintenance Tasks"
        case loginItems = "Login Items"
        case backgroundItems = "Background Items"
        var id: String { rawValue }

        var icon: String {
            switch self {
            case .maintenance: "speedometer"
            case .loginItems: "power"
            case .backgroundItems: "square.3.layers.3d"
            }
        }
    }

    /// Progress of loading login and background items; maintenance tasks need no scan.
    @Published var phase: Phase = .intro
    @Published var memory = MemoryStats.current()
    @Published var volume = VolumeStats.of()

    @Published var tasks = MaintenanceTask.allCases.filter(\.isAvailable)
    @Published var selectedTasks = Set(MaintenanceTask.allCases.filter { $0.isAvailable && $0.recommended })
    @Published var taskStatus: [MaintenanceTask: MaintenanceRunner.Status] = [:]
    @Published var isRunning = false

    @Published var loginItems: [LoginItem] = []
    @Published var selectedLoginItems: Set<LoginItem> = []

    @Published var launchItems: [LaunchItem] = []
    @Published var selectedLaunchItems: Set<LaunchItem> = []
    @Published var message: String?

    private var timer: Timer?

    func startMonitoring() {
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.memory = MemoryStats.current() }
        }
    }

    func stopMonitoring() {
        timer?.invalidate()
        timer = nil
    }

    func scan() {
        phase = .scanning
        Task {
            async let login = Task.detached { LoginItemsService.fetch() }.value
            async let launch = Task.detached { LaunchItemsScanner.scan() }.value
            loginItems = await login
            launchItems = await launch
            selectedLaunchItems = Set(launchItems.filter(\.isBroken))
            volume = VolumeStats.of()
            phase = .results
        }
    }

    func runTasks() {
        let chosen = tasks.filter { selectedTasks.contains($0) }
        guard !chosen.isEmpty else { return }
        isRunning = true
        for task in chosen { taskStatus[task] = .pending }
        Task {
            await MaintenanceRunner.run(chosen) { task, status in
                self.taskStatus[task] = status
            }
            isRunning = false
            memory = MemoryStats.current()
            volume = VolumeStats.of()
        }
    }

    func removeLoginItems() {
        let chosen = loginItems.filter { selectedLoginItems.contains($0) }
        Task {
            let failed = await Task.detached { chosen.filter { !LoginItemsService.remove($0) } }.value
            message = failed.isEmpty ? "Removal complete!" : "Some login items remained. Please try again."
            loginItems = await Task.detached { LoginItemsService.fetch() }.value
            selectedLoginItems = []
        }
    }

    func removeLaunchItems() {
        let chosen = launchItems.filter { selectedLaunchItems.contains($0) }
        Task {
            let outcome = await LaunchItemsScanner.remove(chosen)
            message = outcome.failed.isEmpty
                ? "\(outcome.removed.count) background items successfully removed"
                : "Some background items remained. Please make sure you quit all of the related applications and try again."
            launchItems = await Task.detached { LaunchItemsScanner.scan() }.value
            selectedLaunchItems = []
        }
    }

    func badge(for section: Section) -> String? {
        switch section {
        case .maintenance: return "\(tasks.count)"
        case .loginItems: return phase == .results ? "\(loginItems.count)" : nil
        case .backgroundItems: return phase == .results ? "\(launchItems.count)" : nil
        }
    }

    func toggle<T: Hashable>(_ value: T, in set: inout Set<T>) {
        if set.contains(value) { set.remove(value) } else { set.insert(value) }
    }
}
