import AppKit
import SwiftUI

@main
struct FathomApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate

    var body: some Scene {
        MenuBarExtra {
            StatusPanel()
                .environment(StatusModel.shared)
                .environment(AppUpdate.shared)
        } label: {
            MenuBarLabel()
                .environment(StatusModel.shared)
                .environment(AppUpdate.shared)
        }
        .menuBarExtraStyle(.window)
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        let bundleID = Bundle.main.bundleIdentifier ?? "com.mehmetaliakyol.Fathom"
        let others = NSRunningApplication.runningApplications(withBundleIdentifier: bundleID)
            .filter { $0 != .current }
        let probe = CommandLine.arguments.contains("--dump")
            || CommandLine.arguments.contains("--verify-zip")
            || CommandLine.arguments.contains("--check-update")
            || CommandLine.arguments.contains("--label-sizes")
        if !others.isEmpty && !probe {
            NSApp.terminate(nil)
            return
        }

        if UserDefaults.standard.bool(forKey: Pref.dock) {
            NSApp.setActivationPolicy(.regular)
        }

        if CommandLine.arguments.contains("--label-sizes") {
            let ok = MenuBarBadge.sampleWidthsMatch()
            print(ok ? "label-sizes match" : "label-sizes differ")
            if let path = ProcessInfo.processInfo.environment["FATHOM_LABEL_PREVIEW"] {
                MenuBarBadge.exportPreview(to: URL(fileURLWithPath: path))
                print("preview \(path)")
            }
            exit(ok ? 0 : 1)
        }

        if CommandLine.arguments.contains("--dump") {
            Task { @MainActor in
                StatusModel.shared.sample()
                try? await Task.sleep(for: .milliseconds(1100))
                StatusModel.shared.sample()
                print(StatusModel.shared.debugLine())
                fflush(stdout)
                NSApp.terminate(nil)
            }
            return
        }

        if let flag = CommandLine.arguments.firstIndex(of: "--verify-zip"),
           CommandLine.arguments.indices.contains(flag + 1) {
            let url = URL(fileURLWithPath: CommandLine.arguments[flag + 1])
            Task.detached {
                do {
                    let staged = try AppUpdate.verifyZip(at: url)
                    print("verified \(staged)")
                } catch {
                    fputs("\(error.localizedDescription)\n", stderr)
                    exit(1)
                }
                exit(0)
            }
            return
        }

        if CommandLine.arguments.contains("--check-update") {
            Task { @MainActor in
                await AppUpdate.shared.check(installIfAutomatic: false)
                print("local \(AppUpdate.localVersion)")
                print(AppUpdate.shared.settingsNote)
                fflush(stdout)
                NSApp.terminate(nil)
            }
            return
        }

        StatusModel.shared.start()
        Task { await AppUpdate.shared.checkIfDue() }
        let show = ProcessInfo.processInfo.environment["FATHOM_SHOW"] == "1"
        let firstLaunch = !UserDefaults.standard.bool(forKey: Pref.didShowIntro)
        if show || firstLaunch {
            UserDefaults.standard.set(true, forKey: Pref.didShowIntro)
            DispatchQueue.main.async {
                WindowPresenter.shared.show(intro: firstLaunch || show)
            }
        }
        if ProcessInfo.processInfo.environment["FATHOM_SETTINGS"] == "1" {
            DispatchQueue.main.async {
                WindowPresenter.shared.showSettings()
            }
        }
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        false
    }
}
