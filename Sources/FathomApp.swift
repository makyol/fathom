import AppKit
import SwiftUI

@main
struct FathomApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate

    var body: some Scene {
        MenuBarExtra {
            StatusPanel()
                .environment(StatusModel.shared)
        } label: {
            MenuBarLabel()
                .environment(StatusModel.shared)
        }
        .menuBarExtraStyle(.window)
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        let bundleID = Bundle.main.bundleIdentifier ?? "com.mehmetaliakyol.Fathom"
        let others = NSRunningApplication.runningApplications(withBundleIdentifier: bundleID)
            .filter { $0 != .current }
        if !others.isEmpty && !CommandLine.arguments.contains("--dump") {
            NSApp.terminate(nil)
            return
        }

        if UserDefaults.standard.bool(forKey: Pref.dock) {
            NSApp.setActivationPolicy(.regular)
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

        StatusModel.shared.start()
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
