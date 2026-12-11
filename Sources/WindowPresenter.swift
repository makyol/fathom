import AppKit
import SwiftUI

@MainActor
final class WindowPresenter {
    static let shared = WindowPresenter()
    private var window: NSWindow?

    private var settingsWindow: NSWindow?

    func show(intro: Bool) {
        StatusModel.shared.showIntro = intro
        NSApp.activate(ignoringOtherApps: true)
        if let window {
            window.makeKeyAndOrderFront(nil)
            return
        }
        let root = StatusPanel()
            .environment(StatusModel.shared)
            .environment(AppUpdate.shared)
            .padding(10)
            .frame(width: 324)
        let host = NSHostingController(rootView: root)
        let window = NSWindow(contentViewController: host)
        window.title = "Fathom"
        window.styleMask = [.titled, .closable, .miniaturizable]
        window.isReleasedWhenClosed = false
        window.center()
        window.setFrameAutosaveName("FathomMain")
        window.makeKeyAndOrderFront(nil)
        self.window = window
    }

    func showSettings() {
        NSApp.activate(ignoringOtherApps: true)
        if let settingsWindow {
            settingsWindow.makeKeyAndOrderFront(nil)
            return
        }
        let root = SettingsView()
            .environment(StatusModel.shared)
            .environment(AppUpdate.shared)
            .frame(width: 480, height: 640)
        let host = NSHostingController(rootView: root)
        host.view.frame = NSRect(x: 0, y: 0, width: 480, height: 640)
        let window = NSWindow(contentViewController: host)
        window.title = "Fathom Settings"
        window.styleMask = [.titled, .closable, .miniaturizable]
        window.isReleasedWhenClosed = false
        window.setContentSize(NSSize(width: 480, height: 640))
        window.center()
        window.setFrameAutosaveName("FathomSettings2")
        window.makeKeyAndOrderFront(nil)
        settingsWindow = window
    }
}
