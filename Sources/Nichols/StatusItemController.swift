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
            button.image = Self.templateIcon()
            button.image?.isTemplate = true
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
    private static func templateIcon() -> NSImage {
        let size = NSSize(width: 18, height: 18)
        let image = NSImage(size: size)
        image.lockFocus()
        NSColor.black.setStroke()
        let bar = NSBezierPath(roundedRect: NSRect(x: 1, y: 1, width: 16, height: 7), xRadius: 2, yRadius: 2)
        bar.fill()
        let head = NSBezierPath(ovalIn: NSRect(x: 5, y: 9, width: 8, height: 7))
        head.fill()
        image.unlockFocus()
        image.isTemplate = true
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
