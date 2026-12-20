import AppKit
import ApplicationServices

/// Puts items on the general pasteboard and, on request, pastes them into the frontmost app.
@MainActor
enum PasteService {
    /// Writes the items to the pasteboard. Returns false when there was nothing usable,
    /// for example when every selected file is missing.
    static func write(_ items: [DropbiteItem], core: DropbiteCore, to pasteboard: NSPasteboard = .general) async -> Bool {
        guard !items.isEmpty else { return false }

        let textOnly = items.allSatisfy { $0.kind == .text || $0.kind == .link }
        if textOnly {
            let text = items.compactMap(\.text).joined(separator: "\n")
            guard !text.isEmpty else { return false }
            pasteboard.clearContents()
            return pasteboard.setString(text, forType: .string)
        }

        // Resolving files touches the disk, so it happens off the main thread.
        let resolved = await Task.detached(priority: .userInitiated) { () -> [(item: DropbiteItem, urls: [URL])] in
            items.map { ($0, core.exportURLs(for: $0)) }
        }.value

        // A single picture is written as image data and as a file, so it pastes
        // into both documents and Finder.
        if resolved.count == 1, let entry = resolved.first, let url = entry.urls.first, entry.urls.count == 1,
           entry.item.kind == .screenshot || entry.item.kind == .image {
            let imageData = await Task.detached(priority: .userInitiated) { () -> (png: Data?, tiff: Data?) in
                guard let data = try? Data(contentsOf: url), data.count < 64 * 1_048_576 else { return (nil, nil) }
                let isPNG = url.pathExtension.lowercased() == "png"
                let tiff = NSImage(data: data)?.tiffRepresentation
                return (isPNG ? data : nil, tiff)
            }.value
            let pasteboardItem = NSPasteboardItem()
            pasteboardItem.setString(url.absoluteString, forType: .fileURL)
            if let png = imageData.png { pasteboardItem.setData(png, forType: .png) }
            if let tiff = imageData.tiff { pasteboardItem.setData(tiff, forType: .tiff) }
            pasteboard.clearContents()
            return pasteboard.writeObjects([pasteboardItem])
        }

        var objects: [NSPasteboardWriting] = []
        for entry in resolved {
            if entry.item.kind == .text || entry.item.kind == .link {
                if let text = entry.item.text { objects.append(text as NSString) }
            } else {
                objects.append(contentsOf: entry.urls.map { $0 as NSURL })
            }
        }
        guard !objects.isEmpty else { return false }
        pasteboard.clearContents()
        return pasteboard.writeObjects(objects)
    }

    /// True when Dropbite may send keystrokes. Pasting with ⌘Return needs the Accessibility permission.
    static var canPaste: Bool {
        AXIsProcessTrusted()
    }

    /// Shows the system prompt that leads to the Accessibility settings.
    static func requestPastePermission() {
        let options = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
        _ = AXIsProcessTrustedWithOptions(options)
    }

    /// Sends ⌘V to the frontmost app after a short delay that lets the panel close.
    static func sendPasteKeystroke() {
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) {
            let source = CGEventSource(stateID: .combinedSessionState)
            let keyV: CGKeyCode = 9
            let down = CGEvent(keyboardEventSource: source, virtualKey: keyV, keyDown: true)
            let up = CGEvent(keyboardEventSource: source, virtualKey: keyV, keyDown: false)
            down?.flags = .maskCommand
            up?.flags = .maskCommand
            down?.post(tap: .cgAnnotatedSessionEventTap)
            up?.post(tap: .cgAnnotatedSessionEventTap)
        }
    }
}
