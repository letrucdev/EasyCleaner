import Darwin
import Foundation

/// RAM usage from `host_statistics64`, the same source PerformanceService imports.
struct MemoryStats {
    let total: Int64
    let app: Int64
    let wired: Int64
    let compressed: Int64
    let cached: Int64
    let free: Int64

    var used: Int64 { app + wired + compressed }
    var usedFraction: Double { total > 0 ? Double(used) / Double(total) : 0 }

    static func current() -> MemoryStats? {
        var stats = vm_statistics64()
        var count = mach_msg_type_number_t(MemoryLayout<vm_statistics64_data_t>.stride / MemoryLayout<integer_t>.stride)
        let result = withUnsafeMutablePointer(to: &stats) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                host_statistics64(mach_host_self(), HOST_VM_INFO64, $0, &count)
            }
        }
        guard result == KERN_SUCCESS else { return nil }
        let page = Int64(vm_kernel_page_size)
        let app = Int64(stats.internal_page_count) - Int64(stats.purgeable_count)
        return MemoryStats(
            total: Int64(ProcessInfo.processInfo.physicalMemory),
            app: max(app, 0) * page,
            wired: Int64(stats.wire_count) * page,
            compressed: Int64(stats.compressor_page_count) * page,
            cached: (Int64(stats.external_page_count) + Int64(stats.purgeable_count)) * page,
            free: Int64(stats.free_count) * page
        )
    }
}

/// Startup volume capacities, including the purgeable portion macOS can reclaim.
struct VolumeStats {
    let name: String
    let total: Int64
    let available: Int64
    let availableForImportant: Int64

    var used: Int64 { total - available }
    var purgeable: Int64 { max(availableForImportant - available, 0) }

    static func of(_ url: URL = URL(fileURLWithPath: "/")) -> VolumeStats? {
        let keys: Set<URLResourceKey> = [
            .volumeLocalizedNameKey, .volumeTotalCapacityKey, .volumeAvailableCapacityKey,
            .volumeAvailableCapacityForImportantUsageKey,
        ]
        guard let v = try? url.resourceValues(forKeys: keys), let total = v.volumeTotalCapacity else { return nil }
        let available = Int64(v.volumeAvailableCapacity ?? 0)
        return VolumeStats(
            name: v.volumeLocalizedName ?? "Macintosh HD", total: Int64(total), available: available,
            availableForImportant: v.volumeAvailableCapacityForImportantUsage ?? available
        )
    }
}
