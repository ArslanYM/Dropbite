import AppKit
import SwiftUI

/// Reads dropped content from a dragging pasteboard.
enum DropReader {
    static let acceptedTypes: [NSPasteboard.PasteboardType] = [.fileURL, .URL, .png, .tiff, .string]

    /// Files and folders become one payload each; otherwise web addresses, an image or text.
    /// A list of addresses becomes one link each, so they can be sorted and opened one by one.
    static func payloads(from pasteboard: NSPasteboard) -> [DropPayload] {
        let fileOptions: [NSPasteboard.ReadingOptionKey: Any] = [.urlReadingFileURLsOnly: true]
        if let urls = pasteboard.readObjects(forClasses: [NSURL.self], options: fileOptions) as? [URL], !urls.isEmpty {
            return urls.map { DropPayload(content: .files([$0])) }
        }
        if let urls = pasteboard.readObjects(forClasses: [NSURL.self], options: nil) as? [URL], !urls.isEmpty {
            return urls.map { DropPayload(content: .link($0.absoluteString)) }
        }
        if let data = pasteboard.data(forType: .png) ?? pasteboard.data(forType: .tiff) {
            return [DropPayload(content: .image(data))]
        }
        if let text = pasteboard.string(forType: .string),
           !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            if let links = ClipboardParser.urls(in: text) {
                return links.map { DropPayload(content: .link($0)) }
            }
            return [DropPayload(content: .text(text))]
        }
        return []
    }
}

/// The panel's content view. It is the `NSDraggingDestination` for everything
/// dropped onto the panel, and it hosts the SwiftUI view hierarchy.
final class PanelDropView: NSView {
    weak var model: PanelViewModel?

    init(model: PanelViewModel, content: NSView) {
        self.model = model
        super.init(frame: content.frame)
        content.autoresizingMask = [.width, .height]
        addSubview(content)
        registerForDraggedTypes(DropReader.acceptedTypes)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    /// Drags that started inside Dropbite are not dropped back into it.
    private func accepts(_ sender: NSDraggingInfo) -> Bool {
        sender.draggingSource == nil
    }

    override func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation {
        guard accepts(sender) else { return [] }
        model?.isDropTargeted = true
        return .copy
    }

    override func draggingUpdated(_ sender: NSDraggingInfo) -> NSDragOperation {
        accepts(sender) ? .copy : []
    }

    override func draggingExited(_ sender: NSDraggingInfo?) {
        model?.isDropTargeted = false
    }

    override func draggingEnded(_ sender: NSDraggingInfo) {
        model?.isDropTargeted = false
    }

    override func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
        model?.isDropTargeted = false
        guard accepts(sender), let model else { return false }
        let payloads = DropReader.payloads(from: sender.draggingPasteboard)
        guard !payloads.isEmpty else { return false }
        model.select(tab: .pinned)
        Task { await model.core.ingestDrop(payloads) }
        // A panel opened by dragging onto the menu bar icon has no focus yet.
        window?.makeKey()
        return true
    }
}

/// An invisible layer over each card that handles clicks, the context menu and
/// dragging out. AppKit is used here because a SwiftUI drag carries only one item,
/// and Dropbite drags the whole selection.
struct ItemInteractionView: NSViewRepresentable {
    let item: DropbiteItem
    let model: PanelViewModel

    func makeNSView(context: Context) -> ItemInteractionNSView {
        let view = ItemInteractionNSView()
        view.item = item
        view.model = model
        return view
    }

    func updateNSView(_ view: ItemInteractionNSView, context: Context) {
        view.item = item
        view.model = model
    }
}

final class ItemInteractionNSView: NSView, NSDraggingSource {
    var item: DropbiteItem?
    weak var model: PanelViewModel?

    private var mouseDownEvent: NSEvent?
    private var didDrag = false

    override var acceptsFirstResponder: Bool { false }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func mouseDown(with event: NSEvent) {
        mouseDownEvent = event
        didDrag = false
        if let item { model?.mouseDown(on: item, modifiers: event.modifierFlags) }
    }

    override func mouseDragged(with event: NSEvent) {
        guard !didDrag, let down = mouseDownEvent, let item, let model else { return }
        let distance = hypot(
            event.locationInWindow.x - down.locationInWindow.x,
            event.locationInWindow.y - down.locationInWindow.y)
        guard distance > 4 else { return }
        didDrag = true

        let draggingItems = makeDraggingItems(for: model.itemsForDrag(startingAt: item), model: model)
        guard !draggingItems.isEmpty else {
            model.show(toast: L("The original file is missing"))
            return
        }
        let session = beginDraggingSession(with: draggingItems, event: down, source: self)
        session.animatesToStartingPositionsOnCancelOrFail = true
        session.draggingFormation = .stack
    }

    override func mouseUp(with event: NSEvent) {
        defer { mouseDownEvent = nil }
        guard !didDrag, let item else { return }
        model?.click(on: item, modifiers: event.modifierFlags, clickCount: event.clickCount)
    }

    override func menu(for event: NSEvent) -> NSMenu? {
        guard let item, let model else { return nil }
        return model.contextMenu(for: item)
    }

    /// One dragging item per file, or per piece of text.
    private func makeDraggingItems(for items: [DropbiteItem], model: PanelViewModel) -> [NSDraggingItem] {
        var result: [NSDraggingItem] = []
        for item in items {
            let writers: [NSPasteboardWriting]
            if item.kind == .text || item.kind == .link {
                writers = item.text.map { [$0 as NSString] } ?? []
            } else {
                writers = model.core.exportURLs(for: item).map { $0 as NSURL }
            }
            let image = model.core.cachedThumbnail(for: item) ?? Self.placeholderImage(for: item)
            for writer in writers {
                let draggingItem = NSDraggingItem(pasteboardWriter: writer)
                draggingItem.setDraggingFrame(Self.fit(image.size, in: bounds), contents: image)
                result.append(draggingItem)
            }
        }
        return result
    }

    private static func placeholderImage(for item: DropbiteItem) -> NSImage {
        if let path = item.filePaths.first {
            return NSWorkspace.shared.icon(forFile: path)
        }
        let symbol = item.kind == .link ? "link" : "doc.text"
        return NSImage(systemSymbolName: symbol, accessibilityDescription: nil) ?? NSImage()
    }

    private static func fit(_ size: NSSize, in bounds: NSRect) -> NSRect {
        guard size.width > 0, size.height > 0 else { return bounds }
        let scale = min(bounds.width / size.width, bounds.height / size.height, 1)
        let fitted = NSSize(width: size.width * scale, height: size.height * scale)
        return NSRect(
            x: bounds.midX - fitted.width / 2, y: bounds.midY - fitted.height / 2,
            width: fitted.width, height: fitted.height)
    }

    // MARK: NSDraggingSource

    /// Like Finder, dragging out copies. The original is never moved, and Dropbite's
    /// own panel is not a valid target for its own items.
    func draggingSession(
        _ session: NSDraggingSession, sourceOperationMaskFor context: NSDraggingContext
    ) -> NSDragOperation {
        context == .outsideApplication ? .copy : []
    }
}
