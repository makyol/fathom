import SwiftUI

struct Sparkline: View {
    var values: [Double]
    var ceiling: Double
    var color: Color = .primary

    var body: some View {
        Canvas { context, size in
            let limit = max(ceiling, 0.001)
            let baseline = Path { path in
                path.move(to: CGPoint(x: 0, y: size.height - 1))
                path.addLine(to: CGPoint(x: size.width, y: size.height - 1))
            }
            context.stroke(baseline, with: .color(.primary.opacity(0.12)), lineWidth: 1)
            guard values.count >= 2 else { return }

            let step = size.width / CGFloat(max(values.count - 1, 1))
            var line = Path()
            for (index, value) in values.enumerated() {
                let x = CGFloat(index) * step
                let y = size.height - (CGFloat(min(max(value, 0) / limit, 1)) * (size.height - 2)) - 1
                let point = CGPoint(x: x, y: y)
                if index == 0 { line.move(to: point) } else { line.addLine(to: point) }
            }
            var fill = line
            fill.addLine(to: CGPoint(x: CGFloat(values.count - 1) * step, y: size.height))
            fill.addLine(to: CGPoint(x: 0, y: size.height))
            fill.closeSubpath()
            context.fill(fill, with: .color(color.opacity(0.10)))
            context.stroke(
                line,
                with: .color(color.opacity(0.9)),
                style: StrokeStyle(lineWidth: 1.25, lineCap: .round, lineJoin: .round)
            )
        }
        .accessibilityHidden(true)
    }
}

struct Meter: View {
    var fraction: Double
    var tint: Color = .primary

    var body: some View {
        GeometryReader { geo in
            let width = max(0, min(1, fraction)) * geo.size.width
            ZStack(alignment: .leading) {
                Capsule().fill(Color.primary.opacity(0.08))
                Capsule().fill(tint.opacity(0.88))
                    .frame(width: width)
            }
        }
        .frame(height: 5)
        .accessibilityHidden(true)
    }
}

struct StatusPanel: View {
    @Environment(StatusModel.self) private var model
    @Environment(AppUpdate.self) private var update

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header
            if model.showIntro {
                Text("Fathom stays in the menu bar. Close this window and click the gauge next to the clock.")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(8)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                    .padding(.bottom, 10)
            }
            cpuSection
            divider
            memorySection
            divider
            storageSection
            divider
            networkSection
            footer
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .frame(width: 304)
    }

    private var header: some View {
        HStack(alignment: .firstTextBaseline) {
            Text("Fathom")
                .font(.system(size: 13, weight: .semibold))
            Text(appVersion)
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(.secondary)
            Spacer()
            HStack(spacing: 5) {
                Circle()
                    .fill(model.statusWord == "Live" ? Color.green.opacity(0.85) : Color.secondary.opacity(0.7))
                    .frame(width: 6, height: 6)
                Text(model.statusWord)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.bottom, 10)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Fathom \(appVersion), \(model.statusWord)")
    }

    private var appVersion: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "—"
    }

    private var cpuSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            metricTitle("CPU", symbol: "cpu", value: model.cpuUsage.map(Format.percent) ?? "—", tint: cpuTint)
            if model.hasLoad {
                Text("Load \(Format.load(model.load.0)) · \(Format.load(model.load.1)) · \(Format.load(model.load.2))")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            }
            Sparkline(values: model.cpuHistory, ceiling: 1, color: cpuTint)
                .frame(height: 28)
        }
        .padding(.vertical, 8)
        .help("Share of processor time that wasn't idle, across all cores. Read from the kernel, not estimated.")
        .accessibilityElement(children: .combine)
        .accessibilityLabel(cpuAccess)
    }

    private var memorySection: some View {
        VStack(alignment: .leading, spacing: 6) {
            metricTitle(
                "Memory",
                symbol: "memorychip",
                value: model.memory.map { Format.memory.string(fromByteCount: Int64($0.used)) } ?? "—",
                tint: memoryTint
            )
            if let memory = model.memory {
                HStack(spacing: 0) {
                    Text("of \(Format.memory.string(fromByteCount: Int64(memory.physical))) · ")
                    Text(memory.pressureLabel)
                        .foregroundStyle(memory.pressureIsElevated ? Color.orange : Color.secondary)
                }
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
                .monospacedDigit()
                Meter(fraction: memory.fraction, tint: memoryTint)
                if memory.swapUsed > 100_000_000 {
                    Text("Swap \(Format.memory.string(fromByteCount: Int64(memory.swapUsed)))")
                        .font(.system(size: 11))
                        .foregroundStyle(.tertiary)
                        .monospacedDigit()
                }
            }
        }
        .padding(.vertical, 8)
        .help("App, wired, and compressed memory — the same idea as Activity Monitor's Memory Used. A high number is normal.")
        .accessibilityElement(children: .combine)
        .accessibilityLabel(memoryAccess)
    }

    private var storageSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let boot = model.volumes.first(where: \.isBoot) ?? model.volumes.first {
                volumeBlock(boot, primary: true)
                let others = model.volumes.filter { $0.id != boot.id }
                if !others.isEmpty {
                    ForEach(others) { volume in
                        volumeBlock(volume, primary: false)
                    }
                }
            } else {
                metricTitle("Storage", symbol: "internaldrive", value: "—", tint: .primary)
            }
        }
        .padding(.vertical, 8)
        .help("Free space on the disk right now. The smaller line, when shown, is what Finder reports after counting caches macOS is allowed to delete.")
    }

    private var networkSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                sectionLabel("Network", symbol: "network")
                Spacer()
                Text(model.networkSource)
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            HStack(alignment: .top, spacing: 16) {
                rateColumn("Download", value: model.networkReady ? Format.rate(model.downRate) : "—", tint: .primary)
                rateColumn("Upload", value: model.networkReady ? Format.rate(model.upRate) : "—", tint: .secondary)
            }
            Sparkline(values: model.downHistory, ceiling: netCeiling, color: .primary)
                .frame(height: 22)
                .overlay(alignment: .bottom) {
                    Sparkline(values: model.upHistory, ceiling: netCeiling, color: .primary.opacity(0.45))
                        .frame(height: 22)
                }
            Text("Since open · \(Format.disk.string(fromByteCount: Int64(model.sessionDown))) received · \(Format.disk.string(fromByteCount: Int64(model.sessionUp))) sent")
                .font(.system(size: 11))
                .foregroundStyle(.tertiary)
                .monospacedDigit()
            if model.interfaces.count >= 2 || model.interfaces.contains(where: { $0.kind != .physical }) {
                VStack(alignment: .leading, spacing: 3) {
                    ForEach(model.interfaces) { item in
                        HStack {
                            Text(item.kind == .tunnel ? "VPN" : item.displayName)
                                .foregroundStyle(.secondary)
                            Spacer()
                            Text("↓ \(Format.rate(item.down))  ↑ \(Format.rate(item.up))")
                                .monospacedDigit()
                                .foregroundStyle(.secondary)
                        }
                        .font(.system(size: 11))
                    }
                }
            }
        }
        .padding(.vertical, 8)
        .help("Live byte counters from Wi-Fi and Ethernet. VPN is listed separately so the same packets are not counted twice.")
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Network, download \(Format.rate(model.downRate)), upload \(Format.rate(model.upRate)), \(model.networkSource)")
    }

    private var footer: some View {
        VStack(alignment: .leading, spacing: 4) {
            if case .available(let version) = update.phase {
                HStack {
                    Text("Version \(version) is ready")
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                    Spacer()
                    QuietButton(title: "Update") { Task { await update.install() } }
                }
            } else if case .downloading = update.phase {
                Text("Installing update…")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
            } else if case .failed(let message) = update.phase {
                Text(message)
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            HStack(spacing: 4) {
                QuietButton(title: "Settings…", shortcut: ",") { openSettings() }
                Spacer()
                QuietButton(title: "Open") { WindowPresenter.shared.show(intro: false) }
                QuietButton(title: "Quit") { NSApp.terminate(nil) }
            }
        }
        .padding(.top, 6)
    }

    private var divider: some View {
        Rectangle()
            .fill(Color.primary.opacity(0.08))
            .frame(height: 1)
    }

    private var cpuTint: Color {
        guard let usage = model.cpuUsage else { return .primary }
        if usage >= 0.95 { return .red }
        if usage >= 0.85 { return .orange }
        return .primary
    }

    private var memoryTint: Color {
        guard let memory = model.memory else { return .primary }
        if memory.pressure >= 8 { return .red }
        if memory.pressure >= 2 { return .orange }
        return .primary
    }

    private var netCeiling: Double {
        max(model.downHistory.max() ?? 0, model.upHistory.max() ?? 0, 1)
    }

    private var cpuAccess: String {
        let usage = model.cpuUsage.map(Format.percent) ?? "unavailable"
        return "CPU \(usage)"
    }

    private var memoryAccess: String {
        guard let memory = model.memory else { return "Memory unavailable" }
        return "Memory \(Format.memory.string(fromByteCount: Int64(memory.used))) of \(Format.memory.string(fromByteCount: Int64(memory.physical))), pressure \(memory.pressureLabel)"
    }

    private func metricTitle(_ title: String, symbol: String, value: String, tint: Color) -> some View {
        HStack(alignment: .firstTextBaseline) {
            sectionLabel(title, symbol: symbol)
            Spacer(minLength: 8)
            Text(value)
                .font(.system(size: 13, weight: .semibold))
                .monospacedDigit()
                .foregroundStyle(tint)
                .contentTransition(.numericText())
        }
    }

    private func sectionLabel(_ title: String, symbol: String) -> some View {
        HStack(spacing: 6) {
            Image(systemName: symbol)
                .font(.system(size: 11, weight: .medium))
                .frame(width: 14)
            Text(title)
                .font(.system(size: 12, weight: .medium))
        }
        .foregroundStyle(.secondary)
    }

    private func volumeBlock(_ volume: VolumeReading, primary: Bool) -> some View {
        let free = Format.disk.string(fromByteCount: volume.available)
        let tint: Color = volume.freeFraction < 0.05 ? .red : (volume.freeFraction < 0.10 ? .orange : .primary)
        return VStack(alignment: .leading, spacing: 6) {
            metricTitle(primary ? "Storage" : volume.name, symbol: "internaldrive", value: "\(free) free", tint: tint)
            Text("\(volume.name) · \(Format.disk.string(fromByteCount: volume.total))")
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
                .monospacedDigit()
            Meter(fraction: volume.usedFraction, tint: tint)
            if volume.reclaimable > volume.available + 5_000_000_000 {
                Text("\(Format.disk.string(fromByteCount: volume.reclaimable)) if macOS clears caches")
                    .font(.system(size: 11))
                    .foregroundStyle(.tertiary)
                    .monospacedDigit()
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(volume.name), \(free) free of \(Format.disk.string(fromByteCount: volume.total))")
    }

    private func rateColumn(_ title: String, value: String, tint: Color) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(.secondary)
            Text(value)
                .font(.system(size: 16, weight: .semibold))
                .monospacedDigit()
                .foregroundStyle(tint)
                .contentTransition(.numericText())
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func openSettings() {
        WindowPresenter.shared.showSettings()
    }
}

private struct QuietButton: View {
    let title: String
    var shortcut: KeyEquivalent?
    let action: () -> Void
    @State private var hover = false

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(hover ? Color.primary : Color.secondary)
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background(hover ? Color.primary.opacity(0.06) : Color.clear, in: Capsule())
        }
        .buttonStyle(.plain)
        .onHover { hover = $0 }
        .modifier(ShortcutModifier(shortcut: shortcut))
    }
}

private struct ShortcutModifier: ViewModifier {
    var shortcut: KeyEquivalent?
    func body(content: Content) -> some View {
        if let shortcut {
            content.keyboardShortcut(shortcut, modifiers: .command)
        } else {
            content
        }
    }
}
