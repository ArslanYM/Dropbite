import AppKit
import SwiftUI

/// The floating panel. It can take keyboard focus without activating Dropbite, so the
/// app the user was working in stays frontmost and can be pasted into.
final class DropbitePanel: NSPanel {
    init() {
        super.init(
            contentRect: NSRect(origin: .zero, size: PanelMetrics.windowSize),
            styleMask: [.borderless, .nonactivatingPanel, .fullSizeContentView],
            backing: .buffered,
            defer: true)
        isFloatingPanel = true
        level = .statusBar
        // Join every Space and float over full-screen apps.
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient, .ignoresCycle]
        hidesOnDeactivate = false
        isReleasedWhenClosed = false
        isMovableByWindowBackground = false
        isOpaque = false
        backgroundColor = .clear
        // The shadow is drawn by the SwiftUI content, so it can animate with the panel.
        hasShadow = false
        animationBehavior = .none
        titleVisibility = .hidden
        setAccessibilityLabel(L("Dropbite"))
    }

    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
}

/// Shows, hides and positions the panel, and routes its key presses.
@MainActor
final class PanelController: NSObject, NSWindowDelegate {
    let panel = DropbitePanel()
    let model: PanelViewModel

    /// Returns the frame of the menu bar icon in screen coordinates.
    var statusItemFrame: (() -> NSRect?)?
    /// Returns the buddy's frame in screen coordinates, or nil while it is hidden.
    var buddyFrame: (() -> NSRect?)?
    /// Called whenever the panel appears, so the clipboard poll returns to its fast rate.
    var onShow: (() -> Void)?

    private let settings: AppSettings
    private var keyMonitor: Any?
    private var lastAutomaticHide = Date.distantPast

    init(model: PanelViewModel, settings: AppSettings) {
        self.model = model
        self.settings = settings
        super.init()

        let hosting = NSHostingView(rootView: PanelRootView(model: model))
        hosting.frame = NSRect(origin: .zero, size: PanelMetrics.windowSize)
        panel.contentView = PanelDropView(model: model, content: hosting)
        panel.delegate = self

        model.onClose = { [weak self] in self?.hide() }
        model.onCommit = { [weak self] paste in
            self?.hide()
            if paste { PasteService.sendPasteKeystroke() }
        }

        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self else { return event }
            return self.handle(event) ? nil : event
        }
    }

    deinit {
        if let keyMonitor { NSEvent.removeMonitor(keyMonitor) }
    }

    var isVisible: Bool { panel.isVisible }

    func toggle() {
        if panel.isVisible {
            hide()
        } else if Date().timeIntervalSince(lastAutomaticHide) > 0.25 {
            // Clicking the menu bar icon first takes focus away (which hides the panel)
            // and then asks to toggle; without this check it would reopen immediately.
            show()
        }
    }

    /// Shows the panel on the screen the user is working on.
    /// - Parameter takingFocus: False while a drag is in progress, so the drag is not interrupted.
    func show(takingFocus: Bool = true) {
        if !panel.isVisible {
            panel.appearance = settings.appearance.appearance
            panel.setFrame(frameForShowing(), display: false)
            model.prepareForShow()
            panel.orderFrontRegardless()
            onShow?()
        }
        if takingFocus {
            panel.makeKey()
        }
    }

    func hide() {
        guard panel.isVisible else { return }
        panel.orderOut(nil)
        model.didHide()
    }

    // MARK: - Positioning

    private func frameForShowing() -> NSRect {
        let size = NSSize(width: PanelMetrics.width, height: PanelMetrics.height)
        let mouse = NSEvent.mouseLocation
        let mouseScreen = NSScreen.screens.first { NSMouseInRect(mouse, $0.frame, false) } ?? NSScreen.main

        var origin: NSPoint
        var screen = mouseScreen

        if settings.panelPosition == .buddy, let buddy = buddyFrame?() {
            // Beside the buddy, as if it were showing what it has eaten.
            let buddyScreen = NSScreen.screens.first { $0.frame.intersects(buddy) } ?? mouseScreen
            let visible = buddyScreen?.visibleFrame ?? buddy
            origin = BuddyPlacement.panelOrigin(buddy: buddy, panelSize: size, visible: visible)
            screen = buddyScreen
        } else if settings.panelPosition == .menuBar, let anchor = statusItemFrame?(), anchor.width > 0 {
            screen = NSScreen.screens.first { $0.frame.intersects(anchor) } ?? mouseScreen
            origin = NSPoint(x: anchor.midX - size.width / 2, y: anchor.minY - size.height - 6)
        } else {
            // Centered on the cursor, slightly above it, like a context palette.
            origin = NSPoint(x: mouse.x - size.width / 2, y: mouse.y - size.height * 0.6)
        }

        if let visible = screen?.visibleFrame {
            let margin: CGFloat = 12
            origin.x = min(max(origin.x, visible.minX + margin), visible.maxX - size.width - margin)
            origin.y = min(max(origin.y, visible.minY + margin), visible.maxY - size.height - margin)
        }
        // The window is larger than the visible panel by the shadow margin on every side.
        let margin = PanelMetrics.shadowMargin
        return NSRect(
            x: origin.x - margin, y: origin.y - margin,
            width: size.width + margin * 2, height: size.height + margin * 2)
    }

    // MARK: - Keyboard

    private func handle(_ event: NSEvent) -> Bool {
        guard event.window === panel else { return false }
        let fieldEditor = panel.firstResponder as? NSTextView
        // Leave keys alone while an input method is composing text.
        if let fieldEditor, fieldEditor.hasMarkedText() { return false }

        let action = PanelKeyMap.action(
            keyCode: event.keyCode,
            modifiers: event.modifierFlags,
            queryIsEmpty: model.query.isEmpty,
            previewVisible: model.previewItem != nil,
            hasTextSelection: (fieldEditor?.selectedRange().length ?? 0) > 0)
        guard let action else { return false }
        model.perform(action)
        return true
    }

    // MARK: - NSWindowDelegate

    /// Clicking anywhere else dismisses the panel, like a menu.
    func windowDidResignKey(_ notification: Notification) {
        guard panel.isVisible else { return }
        lastAutomaticHide = Date()
        hide()
    }
}
