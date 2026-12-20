import AppKit
import SwiftUI

/// The state behind the panel: what is shown, what is selected, and what the keys do.
@MainActor
final class PanelViewModel: ObservableObject {
    @Published var query = "" {
        didSet { if query != oldValue { queryDidChange() } }
    }
    @Published private(set) var tab: PanelTab = .screenshots
    @Published private(set) var sections: [PanelSection] = []
    @Published private(set) var selection = SelectionState()
    @Published private(set) var previewItem: DropbiteItem?
    @Published var isDropTargeted = false
    /// The character shown in the panel, matching the one on screen.
    @Published var buddyKind: BuddyKind = .dino
    @Published private(set) var toast: String?
    /// Changes whenever the search field should take keyboard focus again.
    @Published private(set) var focusToken = 0
    /// Screenshots that arrived since the panel was last opened. They get a "new" dot.
    @Published private(set) var newItemIDs: Set<Int64> = []
    @Published private(set) var hasLoaded = false
    /// False for an instant when the panel opens, so it can spring into place.
    @Published private(set) var isPresented = false
    /// Items that were just copied and give a short bounce as confirmation.
    @Published private(set) var pulsingIDs: Set<Int64> = []

    let core: DropbiteCore

    /// Closes the panel. The flag asks for a paste into the frontmost app afterwards.
    var onCommit: ((_ paste: Bool) -> Void)?
    var onClose: (() -> Void)?
    var onOpenPreferences: (() -> Void)?
    /// Called after Dropbite wrote to the pasteboard, so the clipboard watcher can skip that change.
    var onDidWritePasteboard: (() -> Void)?

    private var order: [Int64] = []
    private var itemsByID: [Int64: DropbiteItem] = [:]
    private var isActive = false
    private var generation = 0
    private var searchDebounce: Task<Void, Never>?
    private var toastTask: Task<Void, Never>?
    private var pendingCursorIndex: Int?
    private var observer: NSObjectProtocol?

    init(core: DropbiteCore) {
        self.core = core
        observer = NotificationCenter.default.addObserver(
            forName: DropbiteCore.didChangeNotification, object: core, queue: .main
        ) { [weak self] _ in
            Task { @MainActor in self?.coreDidChange() }
        }
    }

    deinit {
        if let observer { NotificationCenter.default.removeObserver(observer) }
    }

    var isSearching: Bool {
        !query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var itemCount: Int { order.count }

    var selectedItems: [DropbiteItem] {
        selection.ordered(in: order).compactMap { itemsByID[$0] }
    }

    func isSelected(_ item: DropbiteItem) -> Bool {
        selection.contains(item.id)
    }

    // MARK: - Lifecycle

    /// Resets the panel for a fresh appearance.
    func prepareForShow() {
        isActive = true
        previewItem = nil
        isDropTargeted = false
        toast = nil
        if !query.isEmpty { query = "" }
        selection.clear()
        focusToken += 1
        isPresented = false
        DispatchQueue.main.async { [weak self] in
            withAnimation(Theme.pop) { self?.isPresented = true }
        }
        Task {
            let newIDs = await core.consumeUnviewedScreenshots()
            newItemIDs = newIDs
            if !newIDs.isEmpty { tab = .screenshots }
            reload(animated: false)
            if await core.reconcileMissingFiles() {
                reload(animated: false)
            }
            await core.runCleanup()
        }
    }

    func didHide() {
        isActive = false
        isPresented = false
        pulsingIDs = []
        previewItem = nil
        isDropTargeted = false
        searchDebounce?.cancel()
    }

    private func coreDidChange() {
        guard isActive else { return }
        reload(animated: true)
    }

    private func queryDidChange() {
        searchDebounce?.cancel()
        searchDebounce = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 90_000_000)
            guard !Task.isCancelled else { return }
            self?.selection.clear()
            self?.reload(animated: false)
        }
    }

    func reload(animated: Bool) {
        generation += 1
        let expected = generation
        let tab = self.tab
        let query = self.query.trimmingCharacters(in: .whitespacesAndNewlines)
        Task {
            let loaded = await core.loadSections(tab: tab, query: query)
            guard expected == generation else { return }
            apply(loaded, animated: animated)
        }
    }

    private func apply(_ newSections: [PanelSection], animated: Bool) {
        let newOrder = newSections.flatMap { $0.items.map(\.id) }
        let membershipChanged = Set(newOrder) != Set(order)

        if animated && membershipChanged && hasLoaded {
            withAnimation(.spring(response: 0.34, dampingFraction: 0.82)) {
                sections = newSections
            }
        } else {
            sections = newSections
        }
        order = newOrder
        itemsByID = Dictionary(uniqueKeysWithValues: newSections.flatMap(\.items).map { ($0.id, $0) })
        hasLoaded = true

        selection.prune(to: order)
        if selection.isEmpty, !order.isEmpty {
            let index = min(pendingCursorIndex ?? 0, order.count - 1)
            selection.selectOnly(order[index])
        }
        pendingCursorIndex = nil

        if let previewItem {
            self.previewItem = itemsByID[previewItem.id]
        }
    }

    // MARK: - Keyboard

    func perform(_ action: PanelAction) {
        switch action {
        case .move(let direction, let extend):
            move(direction, extend: extend)
        case .copy:
            commit(selectedItems, paste: false, close: true)
        case .copyKeepingOpen:
            commit(selectedItems, paste: false, close: false)
        case .paste:
            commit(selectedItems, paste: true, close: true)
        case .quickLook:
            if let cursor = selection.cursor, let item = itemsByID[cursor] {
                previewItem = item
            }
        case .closePreview:
            previewItem = nil
            focusToken += 1
        case .remove:
            removeUnpinned(selectedItems)
        case .togglePin:
            togglePin(selectedItems)
        case .selectAll:
            selection.selectAll(order: order)
        case .selectTab(let tab):
            select(tab: tab)
        case .nextTab:
            cycleTab(by: 1)
        case .previousTab:
            cycleTab(by: -1)
        case .openPreferences:
            onOpenPreferences?()
        case .close:
            onClose?()
        }
    }

    private func move(_ direction: MoveDirection, extend: Bool) {
        let current = selection.cursor.flatMap { order.firstIndex(of: $0) }
        guard let target = GridNavigator.target(
            from: current, direction: direction,
            sectionCounts: sections.map(\.items.count), columns: PanelMetrics.columns) else { return }
        let id = order[target]
        if extend {
            selection.extend(to: id, order: order)
        } else {
            selection.selectOnly(id)
        }
        if previewItem != nil {
            previewItem = itemsByID[id]
        }
    }

    func select(tab newTab: PanelTab) {
        if isSearching { query = "" }
        guard newTab != tab || isSearching else { return }
        tab = newTab
        selection.clear()
        previewItem = nil
        reload(animated: false)
    }

    private func cycleTab(by offset: Int) {
        let all = PanelTab.allCases
        let index = all.firstIndex(of: tab) ?? 0
        select(tab: all[(index + offset + all.count) % all.count])
    }

    // MARK: - Mouse

    /// Mouse down selects an unselected item right away, so it can be dragged in one gesture.
    func mouseDown(on item: DropbiteItem, modifiers: NSEvent.ModifierFlags) {
        let flags = modifiers.intersection([.command, .shift])
        if flags.isEmpty, !selection.contains(item.id) {
            selection.selectOnly(item.id)
        }
    }

    /// Mouse up without a drag: plain click, ⌘-click, ⇧-click or double-click.
    func click(on item: DropbiteItem, modifiers: NSEvent.ModifierFlags, clickCount: Int) {
        if modifiers.contains(.command) {
            selection.toggle(item.id)
        } else if modifiers.contains(.shift) {
            selection.extend(to: item.id, order: order)
        } else {
            selection.selectOnly(item.id)
            if clickCount >= 2 {
                commit([item], paste: false, close: true)
            }
        }
        if previewItem != nil, let cursor = selection.cursor {
            previewItem = itemsByID[cursor]
        }
    }

    /// The items a drag that starts on `item` carries: the whole selection if it is part of it.
    func itemsForDrag(startingAt item: DropbiteItem) -> [DropbiteItem] {
        selection.contains(item.id) ? selectedItems : [item]
    }

    /// The items a context menu opened on `item` acts on.
    func itemsForMenu(on item: DropbiteItem) -> [DropbiteItem] {
        if !selection.contains(item.id) {
            selection.selectOnly(item.id)
        }
        return selectedItems
    }

    // MARK: - Actions

    /// VoiceOver's default action: copy the item and close the panel.
    func activate(_ item: DropbiteItem) {
        selection.selectOnly(item.id)
        commit([item], paste: false, close: true)
    }

    func commit(_ items: [DropbiteItem], paste: Bool, close: Bool) {
        let usable = items.filter { !$0.isMissing }
        guard !usable.isEmpty else {
            if !items.isEmpty { show(toast: L("The original file is missing")) }
            return
        }
        if paste, !PasteService.canPaste {
            // Still copy, so the user can paste by hand while the permission prompt is open.
            PasteService.requestPastePermission()
        }
        Task {
            let written = await PasteService.write(usable, core: core)
            guard written else {
                show(toast: L("Nothing to copy"))
                return
            }
            onDidWritePasteboard?()
            // A short bounce confirms the copy before the panel goes away.
            pulsingIDs = Set(usable.map(\.id))
            try? await Task.sleep(nanoseconds: 130_000_000)
            pulsingIDs = []
            if close {
                onCommit?(paste && PasteService.canPaste)
            } else {
                show(toast: usable.count == 1 ? L("Copied") : L("Copied %ld items", usable.count))
            }
        }
    }

    func show(preview item: DropbiteItem) {
        selection.selectOnly(item.id)
        previewItem = item
    }

    /// ⌫ only removes unpinned items, so a pinned item cannot be lost by accident.
    func removeUnpinned(_ items: [DropbiteItem]) {
        let removable = items.filter { !$0.isPinned }
        guard !removable.isEmpty else {
            if !items.isEmpty { show(toast: L("Pinned items are kept. Press ⌘P to unpin first.")) }
            return
        }
        remove(removable)
    }

    func remove(_ items: [DropbiteItem]) {
        guard let first = items.first else { return }
        pendingCursorIndex = order.firstIndex(of: first.id)
        if let previewItem, items.contains(where: { $0.id == previewItem.id }) {
            self.previewItem = nil
        }
        Task { await core.remove(items) }
    }

    func togglePin(_ items: [DropbiteItem]) {
        guard !items.isEmpty else { return }
        let pin = items.contains { !$0.isPinned }
        if let first = items.first { pendingCursorIndex = order.firstIndex(of: first.id) }
        Task {
            await core.setPinned(items, pinned: pin)
            show(toast: pin ? L("Pinned") : L("Unpinned"))
        }
    }

    func keepCopy(of item: DropbiteItem) {
        Task {
            let kept = await core.keepCopy(of: item)
            show(toast: kept ? L("A copy is now kept in Dropbite") : L("The file could not be copied"))
        }
    }

    func showInFinder(_ items: [DropbiteItem]) {
        let urls = items.flatMap { core.exportURLs(for: $0) }
        guard !urls.isEmpty else {
            show(toast: L("The original file is missing"))
            return
        }
        NSWorkspace.shared.activateFileViewerSelecting(urls)
        onClose?()
    }

    func openLink(_ item: DropbiteItem) {
        guard let text = item.text, let url = URL(string: text) else { return }
        NSWorkspace.shared.open(url)
        onClose?()
    }

    func show(toast message: String) {
        toastTask?.cancel()
        toast = message
        toastTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: UInt64(2_200_000_000 / Theme.motionSpeed))
            guard !Task.isCancelled else { return }
            self?.toast = nil
        }
    }

    // MARK: - Context menu

    func contextMenu(for item: DropbiteItem) -> NSMenu {
        let items = itemsForMenu(on: item)
        let menu = NSMenu()
        menu.autoenablesItems = false

        menu.addItem(ClosureMenuItem(L("Copy"), symbol: "doc.on.doc") { [weak self] in
            self?.commit(items, paste: false, close: true)
        })
        menu.addItem(ClosureMenuItem(L("Paste into Frontmost App"), symbol: "arrow.down.doc") { [weak self] in
            self?.commit(items, paste: true, close: true)
        })
        menu.addItem(ClosureMenuItem(L("Quick Look"), symbol: "eye") { [weak self] in
            self?.show(preview: item)
        })
        menu.addItem(.separator())

        let pin = items.contains { !$0.isPinned }
        menu.addItem(ClosureMenuItem(pin ? L("Pin") : L("Unpin"), symbol: pin ? "pin" : "pin.slash") { [weak self] in
            self?.togglePin(items)
        })
        if items.count == 1, item.canKeepCopy {
            menu.addItem(ClosureMenuItem(L("Keep a Copy"), symbol: "square.and.arrow.down") { [weak self] in
                self?.keepCopy(of: item)
            })
        }
        if items.contains(where: { $0.kind.isFileBacked || $0.kind == .image }) {
            menu.addItem(ClosureMenuItem(L("Show in Finder"), symbol: "folder") { [weak self] in
                self?.showInFinder(items)
            })
        }
        if items.count == 1, item.kind == .link {
            menu.addItem(ClosureMenuItem(L("Open Link"), symbol: "safari") { [weak self] in
                self?.openLink(item)
            })
        }
        menu.addItem(.separator())
        menu.addItem(ClosureMenuItem(L("Remove from Dropbite"), symbol: "trash") { [weak self] in
            self?.remove(items)
        })
        return menu
    }
}

/// A menu item that runs a closure.
final class ClosureMenuItem: NSMenuItem {
    private let handler: () -> Void

    init(_ title: String, symbol: String? = nil, keyEquivalent: String = "", handler: @escaping () -> Void) {
        self.handler = handler
        super.init(title: title, action: #selector(fire), keyEquivalent: keyEquivalent)
        target = self
        if let symbol {
            image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)
        }
    }

    @available(*, unavailable)
    required init(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    @objc private func fire() {
        handler()
    }
}
