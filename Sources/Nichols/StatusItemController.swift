import AppKit
import SwiftUI
import NicholsKernel
import NicholsPet

/// Menu bar item + chat popover. The only typing surface, since the Touch Bar
/// has no keyboard.
@MainActor
final class StatusItemController {
    private let model: AppModel
    private let statusItem: NSStatusItem
    private let popover = NSPopover()
    private var eventMonitor: Any?

    init(model: AppModel) {
        self.model = model
        self.statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)

        if let button = statusItem.button {
            if let icon = Self.templateIcon() {
                button.image = icon
            } else {
                button.title = "🐾"
            }
            button.action = #selector(togglePopover)
            button.target = self
            button.toolTip = "\(Brand.displayName) — \(model.petName)"
        }

        popover.behavior = .transient
        popover.animates = true
        popover.contentSize = NSSize(width: 320, height: 380)
        popover.contentViewController = NSHostingController(
            rootView: ChatPopoverView(model: model)
        )

        NotificationCenter.default.addObserver(
            forName: .nicholsFocusChat,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in self?.showPopover(focusInput: true) }
        }
    }

    /// A minimal paw-over-bar glyph, drawn as a template image so it adapts to
    /// the menu bar appearance.
    /// Menu bar icon. An SF Symbol rather than hand-drawn shapes: the previous
    /// lockFocus drawing produced a blank image, so the item existed but was
    /// invisible.
    private static func templateIcon() -> NSImage? {
        let config = NSImage.SymbolConfiguration(pointSize: 15, weight: .regular)
        let image = NSImage(systemSymbolName: "pawprint.fill",
                            accessibilityDescription: Brand.displayName)?
            .withSymbolConfiguration(config)
        image?.isTemplate = true
        return image
    }

    @objc private func togglePopover() {
        if popover.isShown {
            popover.performClose(nil)
        } else {
            showPopover(focusInput: false)
        }
    }

    private func showPopover(focusInput: Bool) {
        guard let button = statusItem.button else { return }
        NSApp.activate(ignoringOtherApps: true)
        popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
        if focusInput {
            NotificationCenter.default.post(name: .nicholsChatDidOpen, object: nil)
        }
    }

    private func applySettingsShortcut() {
        SettingsWindowController.shared.show()
    }
}

extension Notification.Name {
    static let nicholsChatDidOpen = Notification.Name("nichols.chatDidOpen")
}
