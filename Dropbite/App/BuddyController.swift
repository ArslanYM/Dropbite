import AppKit
import Combine
import SwiftUI

/// Watches the whole screen for drags, so the buddy can react before anything
/// reaches it. Mouse events from other apps can be observed without any permission.
@MainActor
final class DragWatcher {
    var onBegan: (() -> Void)?
    var onMoved: ((NSPoint) -> Void)?
    var onEnded: (() -> Void)?

    private var monitor: Any?
    private var detector = DragDetector()
    private var lastCheck: TimeInterval = 0
    private let pasteboard = NSPasteboard(name: .drag)

    func start() {
        guard monitor == nil else { return }
        monitor = NSEvent.addGlobalMonitorForEvents(
            matching: [.leftMouseDown, .leftMouseDragged, .leftMouseUp]
        ) { [weak self] event in
            self?.handle(event)
        }
    }

    func stop() {
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
        if detector.mouseUp() { onEnded?() }
    }

    private func handle(_ event: NSEvent) {
        switch event.type {
        case .leftMouseDown:
            detector.mouseDown(changeCount: pasteboard.changeCount)
            lastCheck = 0
        case .leftMouseDragged:
            // Drag events arrive far more often than the answer can change.
            guard event.timestamp - lastCheck > 0.05 else { return }
            lastCheck = event.timestamp
            if detector.isDragging {
                onMoved?(NSEvent.mouseLocation)
            } else if detector.mouseDragged(changeCount: pasteboard.changeCount) {
                onBegan?()
                onMoved?(NSEvent.mouseLocation)
            }
        case .leftMouseUp:
            if detector.mouseUp() { onEnded?() }
        default:
            break
        }
    }
}

/// The buddy's window: small, borderless, on every Space, above other windows.
/// It never takes keyboard focus, so it cannot interrupt typing.
final class BuddyPanel: NSPanel {
    init() {
        super.init(
            contentRect: .zero,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: true)
        isFloatingPanel = true
        level = .statusBar
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        hidesOnDeactivate = false
        isReleasedWhenClosed = false
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        animationBehavior = .none
    }

    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}

/// The window's content: takes clicks, moves the window when dragged, shows the menu,
/// and is the drop target that feeds the buddy.
final class BuddyHostView: NSView {
    var onClick: (() -> Void)?
    var onMoved: (() -> Void)?
    var onMenu: ((NSEvent) -> Void)?
    var onDragEntered: (() -> Void)?
    var onDragExited: (() -> Void)?
    var onDrop: ((NSPasteboard) -> Bool)?

    private var mouseAtDown = NSPoint.zero
    private var originAtDown = NSPoint.zero
    private var didMove = false

    init(content: NSView) {
        super.init(frame: content.frame)
        content.autoresizingMask = [.width, .height]
        addSubview(content)
        registerForDraggedTypes(DropReader.acceptedTypes)
        setAccessibilityElement(true)
        setAccessibilityRole(.button)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    // The SwiftUI content is only a picture; every event belongs to this view.
    override func hitTest(_ point: NSPoint) -> NSView? {
        frame.contains(point) ? self : nil
    }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func mouseDown(with event: NSEvent) {
        if event.modifierFlags.contains(.control) {
            onMenu?(event)
            return
        }
        mouseAtDown = NSEvent.mouseLocation
        originAtDown = window?.frame.origin ?? .zero
        didMove = false
    }

    override func mouseDragged(with event: NSEvent) {
        let mouse = NSEvent.mouseLocation
        let delta = NSPoint(x: mouse.x - mouseAtDown.x, y: mouse.y - mouseAtDown.y)
        if !didMove, hypot(delta.x, delta.y) < 4 { return }
        didMove = true
        window?.setFrameOrigin(NSPoint(x: originAtDown.x + delta.x, y: originAtDown.y + delta.y))
    }

    override func mouseUp(with event: NSEvent) {
        guard !event.modifierFlags.contains(.control) else { return }
        if didMove {
            onMoved?()
        } else {
            onClick?()
        }
        didMove = false
    }

    override func rightMouseDown(with event: NSEvent) {
        onMenu?(event)
    }

    override func accessibilityPerformPress() -> Bool {
        onClick?()
        return true
    }

    // MARK: NSDraggingDestination

    /// Items dragged out of Dropbite's own panel are already in Dropbite.
    private func accepts(_ sender: NSDraggingInfo) -> Bool {
        sender.draggingSource == nil
    }

    override func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation {
        guard accepts(sender) else { return [] }
        onDragEntered?()
        return .copy
    }

    override func draggingUpdated(_ sender: NSDraggingInfo) -> NSDragOperation {
        accepts(sender) ? .copy : []
    }

    override func draggingExited(_ sender: NSDraggingInfo?) {
        onDragExited?()
    }

    override func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
        guard accepts(sender) else { return false }
        return onDrop?(sender.draggingPasteboard) ?? false
    }
}

/// Shows the buddy, keeps it where the user put it, and connects it to the rest of Dropbite.
@MainActor
final class BuddyController {
    let model: BuddyModel

    private let settings: AppSettings
    private let core: DropbiteCore
    private let onTogglePanel: () -> Void
    private let makeMenu: () -> NSMenu
    private let panel = BuddyPanel()
    private let hostView: BuddyHostView
    private let dragWatcher = DragWatcher()
    private var cancellables = Set<AnyCancellable>()
    private var screenObserver: NSObjectProtocol?

    /// Room around the character for hops, the badge and the "+1" crumb.
    private static let margin: CGFloat = 30

    init(
        settings: AppSettings,
        core: DropbiteCore,
        onTogglePanel: @escaping () -> Void,
        makeMenu: @escaping () -> NSMenu
    ) {
        self.settings = settings
        self.core = core
        self.onTogglePanel = onTogglePanel
        self.makeMenu = makeMenu
        model = BuddyModel(kind: settings.buddyKind, size: settings.buddySize.points)
        hostView = BuddyHostView(content: NSHostingView(rootView: BuddyStageView(model: model)))
        panel.contentView = hostView

        connectView()
        connectDragWatcher()
        observe()
        setVisible(settings.buddyEnabled)
    }

    deinit {
        if let screenObserver { NotificationCenter.default.removeObserver(screenObserver) }
    }

    /// The character's frame on screen, or nil while it is hidden.
    var characterFrame: NSRect? {
        guard panel.isVisible else { return nil }
        return panel.frame.insetBy(dx: Self.margin, dy: Self.margin)
    }

    // MARK: - Wiring

    private func connectView() {
        hostView.onClick = { [weak self] in self?.onTogglePanel() }
        hostView.onMoved = { [weak self] in self?.savePosition() }
        hostView.onMenu = { [weak self] event in
            guard let self else { return }
            NSMenu.popUpContextMenu(self.makeMenu(), with: event, for: self.hostView)
        }
        hostView.onDragEntered = { [weak self] in self?.model.dragEntered() }
        hostView.onDragExited = { [weak self] in self?.model.dragExited() }
        hostView.onDrop = { [weak self] pasteboard in
            guard let self else { return false }
            let payloads = DropReader.payloads(from: pasteboard)
            guard !payloads.isEmpty else {
                self.model.dragEnded()
                return false
            }
            self.model.eat(count: payloads.count)
            Task { await self.core.ingestDrop(payloads) }
            return true
        }
    }

    private func connectDragWatcher() {
        dragWatcher.onBegan = { [weak self] in self?.model.dragBegan() }
        dragWatcher.onMoved = { [weak self] mouse in
            guard let self, let frame = self.characterFrame else { return }
            self.model.dragMoved(offset: CGSize(width: mouse.x - frame.midX, height: mouse.y - frame.midY))
        }
        dragWatcher.onEnded = { [weak self] in
            // A drop on the buddy is reported just after the mouse goes up.
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { self?.model.dragEnded() }
        }
    }

    private func observe() {
        settings.$buddyEnabled.dropFirst().removeDuplicates()
            .sink { [weak self] enabled in self?.setVisible(enabled) }
            .store(in: &cancellables)

        settings.$buddyKind.dropFirst().removeDuplicates()
            .sink { [weak self] kind in
                self?.model.kind = kind
                self?.model.greet()
                self?.updateAccessibility()
            }
            .store(in: &cancellables)

        settings.$buddySize.dropFirst().removeDuplicates()
            .sink { [weak self] size in
                guard let self else { return }
                // Keep the character's feet where they are while it changes size.
                let anchor = self.characterFrame.map { NSPoint(x: $0.midX, y: $0.minY) }
                self.model.size = size.points
                self.layout(feetAt: anchor)
                self.savePosition()
            }
            .store(in: &cancellables)

        core.$unviewedCount.removeDuplicates()
            .receive(on: DispatchQueue.main)
            .sink { [weak self] count in
                guard let self else { return }
                if count > self.model.badge { self.model.hop() }
                self.model.badge = count
                self.updateAccessibility()
            }
            .store(in: &cancellables)

        screenObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main
        ) { [weak self] _ in
            Task { @MainActor in self?.layout(feetAt: nil) }
        }
    }

    // MARK: - Showing and placing

    private func setVisible(_ visible: Bool) {
        if visible {
            layout(feetAt: nil)
            panel.orderFrontRegardless()
            model.startBlinking()
            dragWatcher.start()
            updateAccessibility()
        } else {
            panel.orderOut(nil)
            model.stopBlinking()
            dragWatcher.stop()
        }
    }

    private var windowSize: NSSize {
        let side = model.size + Self.margin * 2
        return NSSize(width: side, height: side)
    }

    /// Sizes the window and puts it at the saved position, moved onto a screen if needed.
    private func layout(feetAt anchor: NSPoint?) {
        let size = windowSize
        let screens = NSScreen.screens.map(\.visibleFrame)
        var origin: NSPoint
        if let anchor {
            origin = NSPoint(x: anchor.x - size.width / 2, y: anchor.y - Self.margin)
        } else if let saved = settings.buddyOrigin {
            origin = saved
        } else {
            let visible = (NSScreen.main ?? NSScreen.screens.first)?.visibleFrame ?? .zero
            origin = BuddyPlacement.defaultOrigin(windowSize: size, visible: visible)
        }
        origin = BuddyPlacement.clamped(origin: origin, windowSize: size, screens: screens)
        panel.setFrame(NSRect(origin: origin, size: size), display: true)
        updateFacing()
    }

    private func updateFacing() {
        model.restsFacingRight = BuddyPlacement.facesRight(
            buddy: panel.frame, screens: NSScreen.screens.map(\.frame))
    }

    private func savePosition() {
        let origin = BuddyPlacement.clamped(
            origin: panel.frame.origin, windowSize: panel.frame.size,
            screens: NSScreen.screens.map(\.visibleFrame))
        if origin != panel.frame.origin {
            panel.setFrameOrigin(origin)
        }
        settings.buddyOrigin = origin
        updateFacing()
    }

    private func updateAccessibility() {
        var label = L("%@, the Dropbite buddy", model.kind.name)
        if model.badge == 1 {
            label += ", " + L("1 new screenshot")
        } else if model.badge > 1 {
            label += ", " + L("%ld new screenshots", model.badge)
        }
        hostView.setAccessibilityLabel(label)
        hostView.setAccessibilityHelp(L("Click to open Dropbite. Drop files, text or links here to pin them."))
        hostView.toolTip = L("Click to open Dropbite, or drop something here to pin it")
    }
}
