import AppKit
import Combine

/// The menu bar icon: click to open the panel, right-click for the menu,
/// and drop files on it to pin them.
@MainActor
final class StatusItemController: NSObject, NSMenuDelegate, NSWindowDelegate {
    private let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    private let settings: AppSettings
    private let core: DropbiteCore
    private let onTogglePanel: () -> Void
    private let onOpenPanelForDrop: () -> Void
    private let onOpenPreferences: () -> Void
    private var cancellables = Set<AnyCancellable>()

    init(
        settings: AppSettings,
        core: DropbiteCore,
        onTogglePanel: @escaping () -> Void,
        onOpenPanelForDrop: @escaping () -> Void,
        onOpenPreferences: @escaping () -> Void
    ) {
        self.settings = settings
        self.core = core
        self.onTogglePanel = onTogglePanel
        self.onOpenPanelForDrop = onOpenPanelForDrop
        self.onOpenPreferences = onOpenPreferences
        super.init()

        if let button = statusItem.button {
            button.target = self
            button.action = #selector(statusItemClicked(_:))
            button.sendAction(on: [.leftMouseUp, .rightMouseUp])
            button.imagePosition = .imageLeading
            // The status item's window is the drop target for the menu bar icon.
            button.window?.registerForDraggedTypes(DropReader.acceptedTypes)
            button.window?.delegate = self
        }

        core.$unviewedCount.removeDuplicates()
            .combineLatest(settings.$isCapturePaused.removeDuplicates())
            .receive(on: DispatchQueue.main)
            .sink { [weak self] count, paused in
                self?.updateButton(unviewed: count, paused: paused)
            }
            .store(in: &cancellables)
        updateButton(unviewed: core.unviewedCount, paused: settings.isCapturePaused)
    }

    /// The icon's frame on screen, used to place the panel under it.
    var buttonFrame: NSRect? {
        guard let button = statusItem.button, let window = button.window else { return nil }
        return window.convertToScreen(button.convert(button.bounds, to: nil))
    }

    private func updateButton(unviewed: Int, paused: Bool) {
        guard let button = statusItem.button else { return }
        let symbol = paused ? "tray" : "tray.full"
        let image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)
        image?.isTemplate = true
        button.image = image
        button.title = unviewed > 0 ? " \(min(unviewed, 99))" : ""
        button.appearsDisabled = paused

        var description = L("Dropbite")
        if unviewed == 1 {
            description += ", " + L("1 new screenshot")
        } else if unviewed > 1 {
            description += ", " + L("%ld new screenshots", unviewed)
        }
        if paused {
            description += ", " + L("clipboard capture paused")
        }
        button.setAccessibilityLabel(description)
        button.toolTip = description
    }

    // MARK: - Clicks and menu

    @objc private func statusItemClicked(_ sender: Any?) {
        let event = NSApp.currentEvent
        let wantsMenu = event?.type == .rightMouseUp || event?.modifierFlags.contains(.control) == true
        if wantsMenu {
            showMenu()
        } else {
            onTogglePanel()
        }
    }

    private func showMenu() {
        let menu = makeMenu()
        menu.delegate = self
        // Attaching the menu only for this click keeps the left click free for the panel.
        statusItem.menu = menu
        statusItem.button?.performClick(nil)
    }

    func menuDidClose(_ menu: NSMenu) {
        statusItem.menu = nil
    }

    /// The app menu, shared by the menu bar icon and the buddy's right-click.
    func makeMenu() -> NSMenu {
        let menu = NSMenu()

        let open = ClosureMenuItem(L("Open Dropbite")) { [weak self] in self?.onTogglePanel() }
        let combo = settings.hotKey
        if let key = Self.menuKeyEquivalent(for: combo) {
            open.keyEquivalent = key
            open.keyEquivalentModifierMask = combo.modifierFlags
        }
        menu.addItem(open)
        menu.addItem(.separator())

        let pause = ClosureMenuItem(L("Pause Clipboard Capture")) { [weak self] in
            self?.settings.isCapturePaused.toggle()
        }
        pause.state = settings.isCapturePaused ? .on : .off
        menu.addItem(pause)

        menu.addItem(ClosureMenuItem(L("Clear Unpinned…")) { [weak self] in self?.confirmClearUnpinned() })
        menu.addItem(.separator())

        let show = ClosureMenuItem(L("Show Buddy on Screen")) { [weak self] in
            self?.settings.buddyEnabled.toggle()
        }
        show.state = settings.buddyEnabled ? .on : .off
        menu.addItem(show)

        let character = NSMenuItem(title: L("Character"), action: nil, keyEquivalent: "")
        let characters = NSMenu()
        for kind in BuddyKind.allCases {
            let item = ClosureMenuItem(L("%@ the %@", kind.name, kind.species)) { [weak self] in
                self?.settings.buddyKind = kind
            }
            item.state = settings.buddyKind == kind ? .on : .off
            characters.addItem(item)
        }
        character.submenu = characters
        menu.addItem(character)
        menu.addItem(.separator())

        menu.addItem(ClosureMenuItem(L("Preferences…"), keyEquivalent: ",") { [weak self] in
            self?.onOpenPreferences()
        })
        menu.addItem(.separator())
        menu.addItem(ClosureMenuItem(L("Quit Dropbite"), keyEquivalent: "q") { NSApp.terminate(nil) })
        return menu
    }

    private static func menuKeyEquivalent(for combo: KeyCombo) -> String? {
        if combo.keyCode == KeyCombo.default.keyCode { return " " }
        let name = KeyCombo.keyName(for: combo.keyCode)
        return name.count == 1 ? name.lowercased() : nil
    }

    private func confirmClearUnpinned() {
        NSApp.activate(ignoringOtherApps: true)
        let alert = NSAlert()
        alert.messageText = L("Clear all unpinned items?")
        alert.informativeText = L(
            "This removes unpinned clipboard history and screenshot entries from Dropbite. Pinned items stay, and your screenshot files are not deleted.")
        alert.addButton(withTitle: L("Clear Unpinned"))
        alert.addButton(withTitle: L("Cancel"))
        guard alert.runModal() == .alertFirstButtonReturn else { return }
        Task { await core.clearUnpinned() }
    }

    // MARK: - Dropping onto the menu bar icon

    /// Hovering a drag over the icon opens the panel, so the drop can also land there.
    @objc func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation {
        guard sender.draggingSource == nil else { return [] }
        onOpenPanelForDrop()
        return .copy
    }

    @objc func draggingUpdated(_ sender: NSDraggingInfo) -> NSDragOperation {
        sender.draggingSource == nil ? .copy : []
    }

    @objc func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
        guard sender.draggingSource == nil else { return false }
        let payloads = DropReader.payloads(from: sender.draggingPasteboard)
        guard !payloads.isEmpty else { return false }
        Task { await core.ingestDrop(payloads) }
        return true
    }
}
