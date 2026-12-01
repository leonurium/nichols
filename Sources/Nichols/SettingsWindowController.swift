import AppKit
import SwiftUI
import NicholsKernel

/// Hosts the SwiftUI settings tabs in an AppKit window.
///
/// The app uses an AppKit lifecycle (not a SwiftUI `App` scene), so there is no
/// implicit `Settings` scene and `showSettingsWindow:` does not exist. This
/// controller is the single owner of the settings window.
@MainActor
final class SettingsWindowController: NSObject, NSWindowDelegate {
    static let shared = SettingsWindowController()

    private var window: NSWindow?
    private weak var model: AppModel?

    func configure(model: AppModel) {
        self.model = model
    }

    func show() {
        guard let model else { return }

        if let window {
            window.makeKeyAndOrderFront(nil)
            NSApp.activate(ignoringOtherApps: true)
            return
        }

        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 480, height: 380),
            styleMask: [.titled, .closable, .miniaturizable],
            backing: .buffered,
            defer: false
        )
        window.title = L(LocKey.settingsTitle, Brand.displayName)
        window.isReleasedWhenClosed = false
        window.delegate = self
        window.contentView = NSHostingView(rootView: SettingsScene(model: model))
        window.center()
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
        self.window = window
    }

    func windowWillClose(_ notification: Notification) {
        window = nil
    }
}
