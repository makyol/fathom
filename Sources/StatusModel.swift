import Foundation
import Observation

enum Pref {
    static let display = "menuBarDisplay"
    static let refresh = "refreshSeconds"
    static let dock = "showDockIcon"
    static let localLinks = "includeLocalLinks"
    static let didShowIntro = "didShowIntro"
    static let autoUpdate = "installUpdatesAutomatically"
    static let lastUpdateCheck = "lastUpdateCheck"
}

enum MenuBarDisplay: String, CaseIterable, Identifiable {
    case icon
    case cpu
    case network
    case compact
    var id: String { rawValue }
    var title: String {
        switch self {
        case .icon: return "Icon"
        case .cpu: return "CPU"
        case .network: return "Network"
        case .compact: return "CPU and network"
        }
    }
}

@MainActor
@Observable
final class StatusModel {
    static let shared = StatusModel()

    var cpuUsage: Double?
    var load = (0.0, 0.0, 0.0)
    var hasLoad = false
    var cpuHistory: [Double] = []

    var memory: MemoryReading?
    var volumes: [VolumeReading] = []

    var downRate: Double = 0
    var upRate: Double = 0
    var sessionDown: UInt64 = 0
    var sessionUp: UInt64 = 0
    var networkReady = false
    var networkSource = "Network"
    var usingTunnelFallback = false
    var interfaces: [InterfaceRate] = []
    var downHistory: [Double] = []
    var upHistory: [Double] = []

    var cpuAvailable = true
    var memoryAvailable = true
    var networkAvailable = true
    var showIntro = false

    private var timer: Timer?
    private var previousTicks: CPUTicks?
    private var previousCounters: [String: InterfaceCounters] = [:]
    private var previousSampleAt: Date?
    private var names: [String: String] = [:]
    private var nameRefreshAt = Date.distantPast
    private var lastVolumeSample = Date.distantPast
    private var volumeReadInFlight = false
    private let historyLimit = 60
    private let volumeInterval: TimeInterval = 30

    private init() {
        UserDefaults.standard.register(defaults: [
            Pref.display: MenuBarDisplay.network.rawValue,
            Pref.refresh: 1,
            Pref.dock: false,
            Pref.localLinks: false,
            Pref.autoUpdate: true,
        ])
    }

    var display: MenuBarDisplay {
        get { MenuBarDisplay(rawValue: UserDefaults.standard.string(forKey: Pref.display) ?? "") ?? .network }
        set { UserDefaults.standard.set(newValue.rawValue, forKey: Pref.display) }
    }

    var refreshSeconds: Int {
        get {
            let value = UserDefaults.standard.integer(forKey: Pref.refresh)
            return [1, 2, 5].contains(value) ? value : 1
        }
        set { UserDefaults.standard.set(newValue, forKey: Pref.refresh) }
    }

    var includeLocalLinks: Bool {
        get { UserDefaults.standard.bool(forKey: Pref.localLinks) }
        set { UserDefaults.standard.set(newValue, forKey: Pref.localLinks) }
    }

    var statusWord: String {
        if !cpuAvailable && !memoryAvailable && !networkAvailable { return "Unavailable" }
        if cpuUsage == nil || !networkReady { return "Measuring" }
        return "Live"
    }

    func start() {
        sample()
        restartTimer()
    }

    func restartTimer() {
        timer?.invalidate()
        let interval = TimeInterval(refreshSeconds)
        let timer = Timer(timeInterval: interval, repeats: true) { [weak self] _ in
            Task { @MainActor in
                self?.sample()
            }
        }
        timer.tolerance = interval * 0.1
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    func sample() {
        sampleCPU()
        sampleMemory()
        sampleVolumesIfDue()
        sampleNetwork()
    }

    /// Disk inventory can block on a sleeping or network volume. Read it off the menu-bar thread, and not every tick.
    private func sampleVolumesIfDue() {
        let due = volumes.isEmpty || Date().timeIntervalSince(lastVolumeSample) >= volumeInterval
        guard due, !volumeReadInFlight else { return }
        if volumes.isEmpty {
            volumes = Metrics.volumes()
            lastVolumeSample = Date()
            return
        }
        volumeReadInFlight = true
        Task.detached { [weak self] in
            let next = Metrics.volumes()
            let model = self
            await MainActor.run {
                guard let model else { return }
                model.volumes = next
                model.lastVolumeSample = Date()
                model.volumeReadInFlight = false
            }
        }
    }

    func debugLine() -> String {
        let cpu = cpuUsage.map { String(format: "%.1f%%", $0 * 100) } ?? "n/a"
        let mem: String
        if let memory {
            mem = "\(Format.memory.string(fromByteCount: Int64(memory.used)))/\(Format.memory.string(fromByteCount: Int64(memory.physical))) pressure=\(memory.pressureLabel) swap=\(Format.memory.string(fromByteCount: Int64(memory.swapUsed)))"
        } else {
            mem = "n/a"
        }
        let disk: String
        if let boot = volumes.first(where: \.isBoot) ?? volumes.first {
            disk = "\(boot.name) free=\(Format.disk.string(fromByteCount: boot.available)) total=\(Format.disk.string(fromByteCount: boot.total))"
        } else {
            disk = "n/a"
        }
        let loadText = hasLoad ? String(format: "%.2f %.2f %.2f", load.0, load.1, load.2) : "n/a"
        return [
            "cpu=\(cpu) load=\(loadText)",
            "memory=\(mem)",
            "disk=\(disk)",
            "net down=\(Format.rate(downRate)) up=\(Format.rate(upRate)) source=\(networkSource) ready=\(networkReady)",
            "interfaces=\(interfaces.map { "\($0.displayName) ↓\(Format.rate($0.down)) ↑\(Format.rate($0.up))" }.joined(separator: " | "))",
        ].joined(separator: "\n")
    }

    private func sampleCPU() {
        guard let ticks = Metrics.cpuTicks() else {
            cpuAvailable = false
            return
        }
        cpuAvailable = true
        if let previousTicks, let usage = ticks.usage(since: previousTicks) {
            cpuUsage = usage
            push(&cpuHistory, usage)
        }
        previousTicks = ticks
        if let averages = Metrics.loadAverages() {
            load = averages
            hasLoad = true
        }
    }

    private func sampleMemory() {
        if let reading = Metrics.memory() {
            memory = reading
            memoryAvailable = true
        } else {
            memoryAvailable = false
        }
    }

    private func sampleNetwork() {
        guard let counters = Metrics.interfaceCounters() else {
            networkAvailable = false
            return
        }
        networkAvailable = true
        let now = Date()
        if now.timeIntervalSince(nameRefreshAt) > 10 {
            names = Metrics.interfaceNames()
            nameRefreshAt = now
        }
        let primary = Metrics.primaryInterface()
        let elapsed = previousSampleAt.map { now.timeIntervalSince($0) } ?? 0

        var rates: [InterfaceRate] = []
        if elapsed > 0.2, !previousCounters.isEmpty {
            for (name, current) in counters {
                guard let kind = Metrics.kind(of: name), let previous = previousCounters[name] else { continue }
                let down = Double(Metrics.wrappingDelta(current.received, previous.received)) / elapsed
                let up = Double(Metrics.wrappingDelta(current.sent, previous.sent)) / elapsed
                rates.append(InterfaceRate(
                    bsd: name,
                    displayName: names[name] ?? name,
                    down: down,
                    up: up,
                    isPrimary: name == primary,
                    kind: kind
                ))
            }
            let physical = rates.filter { $0.kind == .physical }
            let tunnel = rates.filter { $0.kind == .tunnel }
            let physicalDown = physical.reduce(0) { $0 + $1.down }
            let physicalUp = physical.reduce(0) { $0 + $1.up }
            let tunnelDown = tunnel.reduce(0) { $0 + $1.down }
            let tunnelUp = tunnel.reduce(0) { $0 + $1.up }
            let physicalIdle = physicalDown + physicalUp < 256
            let tunnelBusy = tunnelDown + tunnelUp >= 256
            usingTunnelFallback = physicalIdle && tunnelBusy
            if usingTunnelFallback {
                downRate = tunnelDown
                upRate = tunnelUp
                networkSource = "VPN"
            } else {
                downRate = physicalDown
                upRate = physicalUp
                networkSource = sourceLabel(primary: primary, physical: physical)
            }
            sessionDown &+= UInt64(downRate * elapsed)
            sessionUp &+= UInt64(upRate * elapsed)
            push(&downHistory, downRate)
            push(&upHistory, upRate)
            interfaces = listedInterfaces(rates, primary: primary)
            networkReady = true
        }

        previousCounters = counters
        previousSampleAt = now
    }

    private func sourceLabel(primary: String?, physical: [InterfaceRate]) -> String {
        let busy = physical.filter { $0.total > 1024 }.sorted { $0.total > $1.total }
        if busy.count > 1 {
            return busy.prefix(3).map(\.displayName).joined(separator: " · ")
        }
        if let one = busy.first { return one.displayName }
        if let primary, let name = names[primary] { return name }
        return "Wi-Fi and Ethernet"
    }

    private func listedInterfaces(_ rates: [InterfaceRate], primary: String?) -> [InterfaceRate] {
        let includeLocal = includeLocalLinks
        return rates.filter { rate in
            switch rate.kind {
            case .physical:
                if rate.isPrimary || rate.total > 512 { return true }
                return rate.displayName == "Wi-Fi" || rate.displayName == "Ethernet"
            case .tunnel:
                return rate.total > 512
            case .local:
                return includeLocal && rate.total > 512
            }
        }
        .sorted { lhs, rhs in
            if lhs.isPrimary != rhs.isPrimary { return lhs.isPrimary }
            if lhs.kind != rhs.kind { return lhs.kind == .physical }
            return lhs.total > rhs.total
        }
    }

    private func push(_ history: inout [Double], _ value: Double) {
        history.append(value)
        if history.count > historyLimit {
            history.removeFirst(history.count - historyLimit)
        }
    }
}
