import AppKit
import ServiceManagement
import SwiftUI

struct MenuBarLabel: View {
    @Environment(StatusModel.self) private var model
    @AppStorage(Pref.display) private var displayRaw = MenuBarDisplay.network.rawValue

    private var display: MenuBarDisplay {
        MenuBarDisplay(rawValue: displayRaw) ?? .network
    }

    var body: some View {
        let badge = MenuBarBadge.image(mode: display, cpu: cpuText, down: downText, up: upText)
        Image(nsImage: badge)
            .frame(width: badge.size.width, height: badge.size.height)
            .fixedSize()
            .transaction { $0.animation = nil }
            .accessibilityLabel(accessibilityText)
    }

    private var cpuText: String {
        model.cpuUsage.map(Format.percentMenu) ?? "  —%"
    }

    private var downText: String {
        model.networkReady ? Format.rateCompact(model.downRate) : "  —"
    }

    private var upText: String {
        model.networkReady ? Format.rateCompact(model.upRate) : "  —"
    }

    private var labelText: String {
        switch display {
        case .icon:
            return ""
        case .cpu:
            return cpuText
        case .network:
            return "↓\(downText) ↑\(upText)"
        case .compact:
            return "\(cpuText) ↓\(downText)"
        }
    }

    private var accessibilityText: String {
        let cpu = model.cpuUsage.map { "CPU \(Format.percent($0))" } ?? "CPU measuring"
        let net = model.networkReady
            ? "download \(Format.rate(model.downRate)), upload \(Format.rate(model.upRate))"
            : "network measuring"
        return "Fathom, \(cpu), \(net)"
    }
}

struct SettingsView: View {
    @Environment(StatusModel.self) private var model
    @Environment(AppUpdate.self) private var update
    @AppStorage(Pref.display) private var displayRaw = MenuBarDisplay.network.rawValue
    @AppStorage(Pref.refresh) private var refreshSeconds = 1
    @AppStorage(Pref.dock) private var showDock = false
    @AppStorage(Pref.localLinks) private var includeLocalLinks = false
    @AppStorage(Pref.autoUpdate) private var autoUpdate = true
    @State private var launchAtLogin = SMAppService.mainApp.status == .enabled
    @State private var launchNote: String?

    private var appVersion: String {
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "—"
        let build = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? ""
        return build.isEmpty ? version : "\(version) (\(build))"
    }

    var body: some View {
        Form {
            Section("Menu bar") {
                Picker("Show", selection: $displayRaw) {
                    ForEach(MenuBarDisplay.allCases) { mode in
                        Text(mode.title).tag(mode.rawValue)
                    }
                }
                .pickerStyle(.radioGroup)
            }
            Section("Refresh") {
                Picker("Refresh", selection: $refreshSeconds) {
                    Text("Every second").tag(1)
                    Text("Every 2 seconds").tag(2)
                    Text("Every 5 seconds").tag(5)
                }
                .pickerStyle(.radioGroup)
                .onChange(of: refreshSeconds) { _, _ in
                    model.restartTimer()
                }
                Text("Disk space refreshes about every 30 seconds, off the menu bar thread. Use 5 seconds if a network disk is mounted.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            Section("Software update") {
                Toggle("Install updates automatically", isOn: $autoUpdate)
                Text(update.settingsNote)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                HStack {
                    Button("Check now") {
                        Task { await update.check(installIfAutomatic: false) }
                    }
                    if update.canInstall {
                        Button("Install update") {
                            Task { await update.install() }
                        }
                    }
                }
                Text("Downloads the latest GitHub release, checks the Developer ID signature, then replaces this copy.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            Section("General") {
                Toggle("Open at login", isOn: $launchAtLogin)
                    .onChange(of: launchAtLogin) { _, enabled in
                        applyLaunch(enabled)
                    }
                if let launchNote {
                    Text(launchNote)
                        .font(.callout)
                        .foregroundStyle(.secondary)
                } else {
                    Text("Keep Fathom in the Applications folder if you turn this on.")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
                Toggle("Show in Dock", isOn: $showDock)
                    .onChange(of: showDock) { _, enabled in
                        NSApp.setActivationPolicy(enabled ? .regular : .accessory)
                    }
                Toggle("Include AirDrop and local links", isOn: $includeLocalLinks)
                    .onChange(of: includeLocalLinks) { _, enabled in
                        model.includeLocalLinks = enabled
                    }
            }
            Section {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Version \(appVersion). Fathom reads counters macOS already keeps on this Mac. It does not collect or store them. The only network request is a version check against this project's GitHub releases.")
                    Text("This copy is not sandboxed, so it can keep reading those system counters directly. That also means it cannot be submitted to the Mac App Store.")
                }
                .font(.callout)
                .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
        .frame(width: 460)
        .padding(.top, 8)
        .onAppear {
            launchAtLogin = SMAppService.mainApp.status == .enabled
            if SMAppService.mainApp.status == .requiresApproval {
                launchNote = "Allow Fathom in System Settings → General → Login Items."
            }
        }
    }

    private func applyLaunch(_ enabled: Bool) {
        do {
            if enabled {
                if SMAppService.mainApp.status != .enabled {
                    try SMAppService.mainApp.register()
                }
            } else if SMAppService.mainApp.status == .enabled {
                try SMAppService.mainApp.unregister()
            }
            launchNote = nil
        } catch {
            launchAtLogin = SMAppService.mainApp.status == .enabled
            launchNote = "\(error.localizedDescription) Move Fathom into Applications and try again."
        }
    }
}
