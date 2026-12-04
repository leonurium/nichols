import AppKit
import SwiftUI
import NicholsKernel
import ComposableArchitecture
import NicholsTouchBar

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var model: AppModel!
    private var statusItemController: StatusItemController?

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)

        model = AppModel()
        buildMainMenu()
        SettingsWindowController.shared.configure(model: model)

        NotificationCenter.default.addObserver(
            forName: .nicholsOpenSettings,
            object: nil,
            queue: .main
        ) { _ in
            Task { @MainActor in SettingsWindowController.shared.show() }
        }

        // Injected detection, so the launch gate is testable and the strategy is
        // described in one place (ADR-017).
        guard TouchBarClient.liveValue.isAvailable() else {
            presentNoTouchBarWindow()
            return
        }

        if !UserDefaults.standard.bool(forKey: AppModel.Keys.onboardingDone) {
            OnboardingController.shared.present(model: model) { [weak self] in
                self?.finishOnboarding()
            }
        } else {
            model.start()
            statusItemController = StatusItemController(model: model)
        }
    }

    private func finishOnboarding() {
        UserDefaults.standard.set(true, forKey: AppModel.Keys.onboardingDone)
        model.start()
        statusItemController = StatusItemController(model: model)
    }

    func applicationWillTerminate(_ notification: Notification) {
        model?.stop()
    }

    func applicationDidBecomeActive(_ notification: Notification) {
        model?.updateAnimationGate()
    }

    func applicationDidResignActive(_ notification: Notification) {
        model?.updateAnimationGate()
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        false
    }

    /// Settings must live in the app menu, not a window menu.
    private func buildMainMenu() {
        let mainMenu = NSMenu()

        let appMenuItem = NSMenuItem()
        let appMenu = NSMenu(title: Brand.displayName)

        let about = NSMenuItem(
            title: L(LocKey.menuAbout, Brand.displayName),
            action: #selector(NSApplication.orderFrontStandardAboutPanel(_:)),
            keyEquivalent: ""
        )
        appMenu.addItem(about)
        appMenu.addItem(.separator())

        let settings = NSMenuItem(
            title: L(LocKey.menuSettings),
            action: #selector(openSettings),
            keyEquivalent: ","
        )
        settings.target = self
        appMenu.addItem(settings)

        // The pet's bar takes over the whole Touch Bar while shown, so it is
        // user-toggleable. Off restores brightness/sound/Siri.
        let touchBarItem = NSMenuItem(
            title: "Show pet on Touch Bar",
            action: #selector(toggleTouchBarPet),
            keyEquivalent: ""
        )
        touchBarItem.target = self
        touchBarItem.state = TouchBarPetPreference.enabled ? .on : .off
        appMenu.addItem(touchBarItem)
        touchBarPetMenuItem = touchBarItem

        appMenu.addItem(.separator())

        let hide = NSMenuItem(title: L(LocKey.menuHide, Brand.displayName), action: #selector(NSApplication.hide(_:)), keyEquivalent: "h")
        appMenu.addItem(hide)

        let quit = NSMenuItem(title: L(LocKey.menuQuit, Brand.displayName), action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        appMenu.addItem(quit)

        appMenuItem.submenu = appMenu
        mainMenu.addItem(appMenuItem)

        let windowMenuItem = NSMenuItem()
        let windowMenu = NSMenu(title: "Window")
        windowMenu.addItem(NSMenuItem(title: "Close", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w"))
        windowMenuItem.submenu = windowMenu
        mainMenu.addItem(windowMenuItem)

        NSApp.mainMenu = mainMenu
        NSApp.windowsMenu = windowMenu
    }

    @objc private func openSettings() {
        NotificationCenter.default.post(name: .nicholsOpenSettings, object: nil)
    }

    private func presentNoTouchBarWindow() {
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 420, height: 220),
            styleMask: [.titled, .closable],
            backing: .buffered,
            defer: false
        )
        window.title = Brand.displayName
        window.center()
        window.isReleasedWhenClosed = false
        window.contentView = NSHostingView(rootView: NoTouchBarView())
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
        self.noTouchBarWindow = window
    }

    private var noTouchBarWindow: NSWindow?
    private var touchBarPetMenuItem: NSMenuItem?

    @objc private func toggleTouchBarPet() {
        TouchBarPetPreference.enabled.toggle()
        touchBarPetMenuItem?.state = TouchBarPetPreference.enabled ? .on : .off
        model.setTouchBarPetEnabled(TouchBarPetPreference.enabled)
    }
}
