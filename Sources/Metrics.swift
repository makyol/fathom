import Darwin
import Foundation
import SystemConfiguration

/// Readings Fathom is willing to show.
///
/// CPU is the non-idle share of `host_statistics` ticks since the previous sample.
/// Memory is app + wired + compressed, which is what Activity Monitor calls Memory Used.
/// Storage uses Finder's "available for important usage" figure, so the free number matches Finder.
/// Network rates come from the 64-bit interface table. The 32-bit `getifaddrs`
/// counters stay at zero for inbound Wi-Fi traffic on these Macs, so Download
/// would otherwise read 0 B while a transfer is in progress.
/// VPN tunnels are listed apart from that total: the same packets are already on the physical interface.
struct CPUTicks: Equatable {
    var user: UInt32
    var system: UInt32
    var idle: UInt32
    var nice: UInt32

    func usage(since previous: CPUTicks) -> Double? {
        let user = self.user &- previous.user
        let system = self.system &- previous.system
        let idle = self.idle &- previous.idle
        let nice = self.nice &- previous.nice
        let total = user &+ system &+ idle &+ nice
        guard total > 0 else { return nil }
        return Double(user &+ system &+ nice) / Double(total)
    }
}

struct MemoryReading {
    var used: UInt64
    var physical: UInt64
    var pressure: Int32
    var swapUsed: UInt64
    var swapTotal: UInt64

    var fraction: Double {
        guard physical > 0 else { return 0 }
        return min(1, Double(used) / Double(physical))
    }

    var pressureLabel: String {
        switch pressure {
        case 1: return "Normal"
        case 2: return "Warning"
        case 4: return "Urgent"
        case 8: return "Critical"
        default: return "Unknown"
        }
    }

    var pressureIsElevated: Bool { pressure >= 2 }
}

struct VolumeReading: Identifiable, Equatable {
    var id: String
    var name: String
    var total: Int64
    /// Bytes free right now. Matches `diskutil`'s container free space, not Finder's purgeable-inclusive number.
    var available: Int64
    /// Bytes macOS could free by deleting purgeable caches. Finder often shows this instead.
    var reclaimable: Int64
    var isBoot: Bool

    var usedFraction: Double {
        guard total > 0 else { return 0 }
        return min(1, Double(max(0, total - available)) / Double(total))
    }

    var freeFraction: Double { 1 - usedFraction }
}

struct InterfaceCounters {
    var received: UInt64
    var sent: UInt64
}

struct InterfaceRate: Identifiable, Equatable {
    var bsd: String
    var displayName: String
    var down: Double
    var up: Double
    var isPrimary: Bool
    var kind: InterfaceKind

    var id: String { bsd }
    var total: Double { down + up }
}

enum InterfaceKind {
    case physical
    case tunnel
    case local
}

enum Metrics {
    private static var ifdataMIB: [Int32] = []
    private static var ifdataMIBCount = 0
    private static var knownInterfaces: [(name: String, index: Int32)] = []
    private static var knownInterfacesAt = Date.distantPast
    private static let dynamicStore = SCDynamicStoreCreate(nil, "Fathom" as CFString, nil, nil)
    static func cpuTicks() -> CPUTicks? {
        var info = host_cpu_load_info()
        var count = mach_msg_type_number_t(MemoryLayout<host_cpu_load_info_data_t>.stride / MemoryLayout<integer_t>.stride)
        let result = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                host_statistics(mach_host_self(), HOST_CPU_LOAD_INFO, $0, &count)
            }
        }
        guard result == KERN_SUCCESS else { return nil }
        return CPUTicks(user: info.cpu_ticks.0, system: info.cpu_ticks.1, idle: info.cpu_ticks.2, nice: info.cpu_ticks.3)
    }

    static func loadAverages() -> (Double, Double, Double)? {
        var values = [Double](repeating: 0, count: 3)
        guard getloadavg(&values, 3) == 3 else { return nil }
        return (values[0], values[1], values[2])
    }

    static func memory() -> MemoryReading? {
        var stats = vm_statistics64()
        var count = mach_msg_type_number_t(MemoryLayout<vm_statistics64_data_t>.stride / MemoryLayout<integer_t>.stride)
        let result = withUnsafeMutablePointer(to: &stats) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                host_statistics64(mach_host_self(), HOST_VM_INFO64, $0, &count)
            }
        }
        guard result == KERN_SUCCESS else { return nil }

        let page = UInt64(vm_kernel_page_size)
        let internalCount = UInt64(stats.internal_page_count)
        let purgeable = UInt64(stats.purgeable_count)
        let app = internalCount > purgeable ? internalCount - purgeable : 0
        let used = (app &+ UInt64(stats.wire_count) &+ UInt64(stats.compressor_page_count)) &* page

        var pressure: Int32 = 0
        var pressureLength = MemoryLayout<Int32>.size
        let pressureResult = sysctlbyname("kern.memorystatus_vm_pressure_level", &pressure, &pressureLength, nil, 0)

        var swap = xsw_usage()
        var swapLength = MemoryLayout<xsw_usage>.size
        let swapResult = sysctlbyname("vm.swapusage", &swap, &swapLength, nil, 0)

        return MemoryReading(
            used: used,
            physical: ProcessInfo.processInfo.physicalMemory,
            pressure: pressureResult == 0 ? pressure : -1,
            swapUsed: swapResult == 0 ? swap.xsu_used : 0,
            swapTotal: swapResult == 0 ? swap.xsu_total : 0
        )
    }

    static func volumes() -> [VolumeReading] {
        let keys: Set<URLResourceKey> = [
            .volumeNameKey,
            .volumeTotalCapacityKey,
            .volumeAvailableCapacityKey,
            .volumeAvailableCapacityForImportantUsageKey,
            .volumeUUIDStringKey,
            .volumeIsLocalKey,
        ]
        let root = URL(fileURLWithPath: "/")
        let rootValues = try? root.resourceValues(forKeys: keys)
        let bootID = rootValues?.volumeUUIDString

        var seen = Set<String>()
        var volumes: [VolumeReading] = []

        func append(_ url: URL, values: URLResourceValues?, boot: Bool) {
            guard let total = values?.volumeTotalCapacity, total > 0 else { return }
            let id = values?.volumeUUIDString ?? url.path
            guard seen.insert(id).inserted else { return }
            let available = values?.volumeAvailableCapacity ?? 0
            let reclaimable = values?.volumeAvailableCapacityForImportantUsage ?? Int64(available)
            let name = values?.volumeName?.trimmingCharacters(in: .whitespacesAndNewlines)
            volumes.append(VolumeReading(
                id: id,
                name: (name?.isEmpty == false ? name! : "Volume"),
                total: Int64(total),
                available: max(0, Int64(available)),
                reclaimable: max(0, reclaimable),
                isBoot: boot
            ))
        }

        append(root, values: rootValues, boot: true)

        let mounted = FileManager.default.mountedVolumeURLs(
            includingResourceValuesForKeys: Array(keys),
            options: [.skipHiddenVolumes]
        ) ?? []
        for url in mounted {
            let values = try? url.resourceValues(forKeys: keys)
            let boot = values?.volumeUUIDString == bootID || url.path == "/"
            append(url, values: values, boot: boot)
        }

        return volumes.sorted { lhs, rhs in
            if lhs.isBoot != rhs.isBoot { return lhs.isBoot }
            return lhs.name.localizedCaseInsensitiveCompare(rhs.name) == .orderedAscending
        }
    }

    static func interfaceCounters() -> [String: InterfaceCounters]? {
        if let supplemental = supplementalCounters(), !supplemental.isEmpty {
            return supplemental
        }
        return linkCounters()
    }

    /// Live octet counters. Names come from `getifaddrs`; only those interfaces are queried.
    /// Scanning indexes 1...128 every second woke unused slots and cost two sysctls each.
    private static func supplementalCounters() -> [String: InterfaceCounters]? {
        guard loadIfdataMIB() else { return nil }
        refreshKnownInterfacesIfNeeded()
        guard !knownInterfaces.isEmpty else { return nil }

        var counters: [String: InterfaceCounters] = [:]
        for item in knownInterfaces {
            var mib = ifdataMIB
            mib[ifdataMIBCount] = item.index
            mib[ifdataMIBCount + 1] = 5
            var bytes = [UInt64](repeating: 0, count: 4)
            var length = MemoryLayout<UInt64>.size * bytes.count
            let result = bytes.withUnsafeMutableBytes { raw in
                sysctl(&mib, UInt32(ifdataMIBCount + 2), raw.baseAddress, &length, nil, 0)
            }
            guard result == 0, length >= MemoryLayout<UInt64>.size * 4 else { continue }
            counters[item.name] = InterfaceCounters(received: bytes[1], sent: bytes[3])
        }
        return counters.isEmpty ? nil : counters
    }

    private static func loadIfdataMIB() -> Bool {
        if ifdataMIBCount > 0 { return true }
        var base = [Int32](repeating: 0, count: 8)
        var count = base.count
        guard sysctlnametomib("net.link.generic.ifdata", &base, &count) == 0 else { return false }
        ifdataMIB = base
        ifdataMIBCount = count
        return true
    }

    private static func refreshKnownInterfacesIfNeeded() {
        if !knownInterfaces.isEmpty, Date().timeIntervalSince(knownInterfacesAt) < 10 { return }
        var head: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&head) == 0, let first = head else { return }
        defer { freeifaddrs(head) }
        var found: [(String, Int32)] = []
        var seen = Set<String>()
        var cursor: UnsafeMutablePointer<ifaddrs>? = first
        while let current = cursor {
            let node = current.pointee
            cursor = node.ifa_next
            let name = String(cString: node.ifa_name)
            guard seen.insert(name).inserted, kind(of: name) != nil else { continue }
            let index = name.withCString { if_nametoindex($0) }
            guard index > 0 else { continue }
            found.append((name, Int32(index)))
        }
        knownInterfaces = found
        knownInterfacesAt = Date()
    }

    private static func linkCounters() -> [String: InterfaceCounters]? {
        var head: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&head) == 0, let first = head else { return nil }
        defer { freeifaddrs(head) }

        var counters: [String: InterfaceCounters] = [:]
        var cursor: UnsafeMutablePointer<ifaddrs>? = first
        while let current = cursor {
            let node = current.pointee
            defer { cursor = node.ifa_next }
            guard let address = node.ifa_addr, address.pointee.sa_family == UInt8(AF_LINK),
                  let data = node.ifa_data else { continue }
            let name = String(cString: node.ifa_name)
            let info = data.assumingMemoryBound(to: if_data.self).pointee
            counters[name] = InterfaceCounters(received: UInt64(info.ifi_ibytes), sent: UInt64(info.ifi_obytes))
        }
        return counters
    }

    static func interfaceNames() -> [String: String] {
        guard let all = SCNetworkInterfaceCopyAll() as? [SCNetworkInterface] else { return [:] }
        var names: [String: String] = [:]
        for interface in all {
            guard let bsd = SCNetworkInterfaceGetBSDName(interface).map({ String($0) }) else { continue }
            let display = SCNetworkInterfaceGetLocalizedDisplayName(interface).map { String($0) } ?? bsd
            names[bsd] = display
        }
        return names
    }

    static func primaryInterface() -> String? {
        guard let store = dynamicStore,
              let ipv4 = SCDynamicStoreCopyValue(store, "State:/Network/Global/IPv4" as CFString) as? [String: Any],
              let name = ipv4["PrimaryInterface"] as? String else { return nil }
        return name
    }

    static func kind(of name: String) -> InterfaceKind? {
        if name.hasPrefix("en") || name.hasPrefix("ppp") { return .physical }
        if name.hasPrefix("utun") { return .tunnel }
        if name.hasPrefix("awdl") || name.hasPrefix("llw") || name.hasPrefix("bridge")
            || name.hasPrefix("ap") || name.hasPrefix("nan") {
            return .local
        }
        return nil
    }

    static func wrappingDelta(_ now: UInt64, _ then: UInt64) -> UInt64 {
        now &- then
    }
}
