import AppKit
import os

/// Ties the store and the services together. Every way an item enters, changes or
/// leaves Dropbite goes through here, so the rules live in one place.
///
/// The class is main-actor isolated, but it only coordinates: database work runs on
/// the `ItemStore` actor, and hashing, image conversion and file access run in
/// detached tasks.
@MainActor
final class DropbiteCore: ObservableObject {
    /// Posted on the main thread after the stored items changed.
    static let didChangeNotification = Notification.Name("DropbiteCoreDidChange")

    let paths: AppPaths
    let settings: AppSettings
    let store: ItemStore
    let blobs: BlobStore
    let thumbnails: ThumbnailService
    let ocr = OCRService()

    /// New screenshots the user has not looked at yet. Shown as the menu bar badge.
    @Published private(set) var unviewedCount = 0

    /// Called for each screenshot that appears while Dropbite is running.
    var onNewScreenshot: ((DropbiteItem) -> Void)?

    private var knownScreenshotPaths = Set<String>()
    private let log = Logger(subsystem: "io.github.arslanym.dropbite", category: "core")

    init(paths: AppPaths, settings: AppSettings) throws {
        self.paths = paths
        self.settings = settings
        try paths.createDirectories()
        store = try ItemStore(url: paths.databaseURL)
        blobs = BlobStore(directory: paths.blobsDirectory, exportDirectory: paths.exportDirectory)
        thumbnails = ThumbnailService(directory: paths.thumbnailsDirectory)
    }

    // MARK: - Loading

    /// The sections shown in the panel: search results when there is a query, otherwise one tab.
    func loadSections(tab: PanelTab, query: String) async -> [PanelSection] {
        do {
            if !query.isEmpty {
                let results = try await store.search(query)
                return results.isEmpty ? [] : [PanelSection(id: "results", title: L("Results"), items: results)]
            }
            let items = try await store.items(in: tab)
            if items.isEmpty { return [] }
            if tab == .pinned {
                return KindGrouper.sections(for: items)
            }
            return DayGrouper.sections(for: items, now: Date())
        } catch {
            log.error("Loading items failed: \(String(describing: error), privacy: .public)")
            return []
        }
    }

    func refreshUnviewedCount() async {
        unviewedCount = (try? await store.unviewedScreenshotCount()) ?? 0
    }

    /// Returns the screenshots that were new, and marks everything as viewed.
    func consumeUnviewedScreenshots() async -> Set<Int64> {
        let ids = (try? await store.unviewedScreenshotIDs()) ?? []
        if !ids.isEmpty {
            try? await store.markAllScreenshotsViewed()
            unviewedCount = 0
        }
        return Set(ids)
    }

    // MARK: - Screenshots

    /// Indexes screenshots found by the watcher. The files themselves are never touched.
    func handleScreenshotScan(_ scan: ScreenshotWatcher.Scan) async {
        // On the first scan, only pick up screenshots recent enough to still be in the inbox.
        let days = settings.screenshotExpiryDays > 0 ? settings.screenshotExpiryDays : ExpiryPolicy.defaultScreenshotDays
        let window = TimeInterval(days) * 86_400
        let now = Date()

        var candidates: [ScreenshotFile] = []
        for file in scan.files.sorted(by: { $0.createdAt < $1.createdAt }) {
            guard knownScreenshotPaths.insert(file.url.path).inserted else { continue }
            if scan.isInitial, now.timeIntervalSince(file.createdAt) > window { continue }
            candidates.append(file)
        }

        var inserted: [DropbiteItem] = []
        for file in candidates {
            let new = NewItem(
                source: .screenshot,
                kind: file.kind,
                title: file.url.lastPathComponent,
                filePaths: [file.url.path],
                contentHash: Hashing.sha256(file.url.path),
                byteSize: file.byteSize,
                isViewed: scan.isInitial,
                createdAt: file.createdAt)
            do {
                if let result = try await store.upsert(new, onConflict: .ignore), result.inserted {
                    inserted.append(result.item)
                }
            } catch {
                log.error("Indexing a screenshot failed: \(String(describing: error), privacy: .public)")
            }
        }

        let missingChanged = await reconcileMissingFiles()
        if !inserted.isEmpty || missingChanged {
            await notifyChange()
        }
        for item in inserted {
            if item.kind == .screenshot { scheduleOCR(for: item) }
            if !scan.isInitial { onNewScreenshot?(item) }
        }
    }

    /// Runs OCR for screenshots that were indexed but never recognized, for example after a restart.
    func resumePendingOCR() async {
        let pending = (try? await store.screenshotsAwaitingOCR()) ?? []
        for item in pending {
            scheduleOCR(for: item)
        }
    }

    private func scheduleOCR(for item: DropbiteItem) {
        guard let path = item.filePaths.first else { return }
        let url = URL(fileURLWithPath: path)
        Task { [ocr, store] in
            // An empty string records "OCR ran and found nothing", so it is not retried.
            let text = await ocr.recognizeText(at: url) ?? ""
            try? await store.setOCRText(id: item.id, text: text)
        }
    }

    /// Marks file-backed items whose files disappeared as missing, and clears the mark
    /// if a file comes back. Returns true if anything changed.
    @discardableResult
    func reconcileMissingFiles() async -> Bool {
        guard let entries = try? await store.fileEntries(), !entries.isEmpty else { return false }
        let changes = await Task.detached(priority: .utility) { () -> [(id: Int64, missing: Bool)] in
            let fileManager = FileManager.default
            return entries.compactMap { entry in
                let exists = entry.paths.allSatisfy { fileManager.fileExists(atPath: $0) }
                let missing = !exists && !entry.hasKeptCopy
                return missing == entry.isMissing ? nil : (entry.id, missing)
            }
        }.value
        for change in changes {
            try? await store.setMissing(id: change.id, missing: change.missing)
        }
        return !changes.isEmpty
    }

    // MARK: - Clipboard

    /// Stores one clipboard change. Duplicates move the existing entry to the top.
    func ingestClipboard(_ snapshot: ClipboardSnapshot) async {
        guard let content = ClipboardParser.content(from: snapshot) else { return }
        let blobs = self.blobs
        let maxImageBytes = settings.maxImageBytes
        let new = await Task.detached(priority: .utility) {
            Self.makeItem(
                from: content, source: .clipboard, sourceApp: snapshot.sourceAppName,
                blobs: blobs, maxImageBytes: maxImageBytes)
        }.value
        guard let new else { return }
        do {
            try await store.upsert(new, onConflict: .bump)
            let trimmed = try await store.trimClipboard(limit: settings.historyLimit)
            await removeUnusedBlobs(of: trimmed)
            await notifyChange()
        } catch {
            log.error("Storing a clipboard entry failed: \(String(describing: error), privacy: .public)")
        }
    }

    // MARK: - Drops

    /// Stores things dropped onto the panel or the menu bar icon. Dropped items are pinned.
    func ingestDrop(_ payloads: [DropPayload]) async {
        guard !payloads.isEmpty else { return }
        let blobs = self.blobs
        let maxImageBytes = settings.maxImageBytes
        let items = await Task.detached(priority: .userInitiated) { () -> [NewItem] in
            payloads.compactMap { payload in
                var item = Self.makeItem(
                    from: payload.content, source: .drop, sourceApp: nil,
                    blobs: blobs, maxImageBytes: maxImageBytes)
                item?.isPinned = true
                return item
            }
        }.value
        var changed = false
        for (offset, var item) in items.enumerated() {
            // Keep the drop order stable: later items sort just above earlier ones.
            item.createdAt = item.createdAt.addingTimeInterval(Double(offset) * 0.001)
            do {
                if let result = try await store.upsert(item, onConflict: .bump) {
                    if !result.item.isPinned {
                        try await store.setPinned(ids: [result.item.id], pinned: true)
                    }
                    changed = true
                }
            } catch {
                log.error("Storing a dropped item failed: \(String(describing: error), privacy: .public)")
            }
        }
        if changed { await notifyChange() }
    }

    /// Builds the row for clipboard or dropped content. Runs off the main thread.
    nonisolated static func makeItem(
        from content: ClipboardContent,
        source: ItemSource,
        sourceApp: String?,
        blobs: BlobStore,
        maxImageBytes: Int,
        now: Date = Date()
    ) -> NewItem? {
        switch content {
        case .text(let text):
            return NewItem(
                source: source, kind: .text, title: ItemPresentation.title(forText: text), text: text,
                contentHash: Hashing.sha256("text:" + text), sourceApp: sourceApp,
                byteSize: Int64(text.utf8.count), createdAt: now)

        case .link(let link):
            return NewItem(
                source: source, kind: .link, title: link, text: link,
                contentHash: Hashing.sha256("text:" + link), sourceApp: sourceApp,
                byteSize: Int64(link.utf8.count), createdAt: now)

        case .files(let urls):
            guard !urls.isEmpty else { return nil }
            let paths = urls.map(\.path)
            let title = urls.count == 1 ? urls[0].lastPathComponent : L("%ld files", urls.count)
            let size = urls.count == 1
                ? Int64((try? urls[0].resourceValues(forKeys: [.fileSizeKey]))?.fileSize ?? 0)
                : 0
            return NewItem(
                source: source, kind: .file, title: title, filePaths: paths,
                contentHash: Hashing.sha256("files:" + paths.joined(separator: "\n")),
                sourceApp: sourceApp, byteSize: size, createdAt: now)

        case .image(let data):
            guard let encoded = ImageEncoding.pngForStorage(data, maxBytes: maxImageBytes),
                  let hash = try? blobs.store(data: encoded.data, ext: "png") else { return nil }
            let formatter = DateFormatter()
            formatter.dateFormat = "yyyy-MM-dd 'at' HH.mm.ss"
            return NewItem(
                source: source, kind: .image,
                title: L("Image %@", formatter.string(from: now)) + ".png",
                text: L("%ld × %ld pixels", encoded.pixelWidth, encoded.pixelHeight),
                blobHash: hash, blobExt: "png",
                contentHash: hash, sourceApp: sourceApp,
                byteSize: Int64(encoded.data.count), createdAt: now)
        }
    }

    // MARK: - Changing items

    func remove(_ items: [DropbiteItem]) async {
        guard !items.isEmpty else { return }
        do {
            let deleted = try await store.delete(ids: items.map(\.id))
            await removeUnusedBlobs(of: deleted)
            await notifyChange()
        } catch {
            log.error("Removing items failed: \(String(describing: error), privacy: .public)")
        }
    }

    func setPinned(_ items: [DropbiteItem], pinned: Bool) async {
        guard !items.isEmpty else { return }
        try? await store.setPinned(ids: items.map(\.id), pinned: pinned)
        await notifyChange()
    }

    /// Copies the item's file into the blob store, so the item survives the original moving.
    func keepCopy(of item: DropbiteItem) async -> Bool {
        guard item.canKeepCopy, let path = item.filePaths.first else { return false }
        let blobs = self.blobs
        let stored = await Task.detached(priority: .userInitiated) {
            try? blobs.storeCopy(of: URL(fileURLWithPath: path))
        }.value
        guard let stored else { return false }
        try? await store.setBlob(id: item.id, hash: stored.hash, ext: stored.ext)
        await notifyChange()
        return true
    }

    func clearUnpinned() async {
        if let deleted = try? await store.deleteAllUnpinned() {
            await removeUnusedBlobs(of: deleted)
        }
        await notifyChange()
    }

    /// Applies the expiry times and the history limit, and bounds the caches.
    func runCleanup() async {
        let policy = settings.expiryPolicy
        var removed: [DropbiteItem] = []
        do {
            removed += try await store.deleteExpired(
                now: Date(),
                clipboardLifetime: policy.clipboardLifetime,
                screenshotLifetime: policy.screenshotLifetime)
            removed += try await store.trimClipboard(limit: settings.historyLimit)
            try await store.pruneDismissed(olderThan: Date().addingTimeInterval(-365 * 86_400))
        } catch {
            log.error("Cleanup failed: \(String(describing: error), privacy: .public)")
        }
        await removeUnusedBlobs(of: removed)

        let thumbnails = self.thumbnails
        Task.detached(priority: .background) {
            thumbnails.prune(olderThan: Date().addingTimeInterval(-60 * 86_400))
        }
        if !removed.isEmpty { await notifyChange() }
    }

    private func removeUnusedBlobs(of items: [DropbiteItem]) async {
        for item in items {
            guard let hash = item.blobHash else { continue }
            let stillUsed = (try? await store.isBlobReferenced(hash: hash)) ?? true
            if !stillUsed {
                let blobs = self.blobs
                let ext = item.blobExt
                Task.detached(priority: .utility) { blobs.remove(hash: hash, ext: ext) }
            }
        }
    }

    private func notifyChange() async {
        await refreshUnviewedCount()
        NotificationCenter.default.post(name: Self.didChangeNotification, object: self)
    }

    // MARK: - Files behind an item

    /// Where the item's content may be found, best candidate first. Does not touch the disk.
    nonisolated func candidateURLs(for item: DropbiteItem) -> [URL] {
        var urls: [URL] = []
        if item.kind.isFileBacked, let path = item.filePaths.first {
            urls.append(URL(fileURLWithPath: path))
        }
        if let hash = item.blobHash {
            urls.append(blobs.url(hash: hash, ext: item.blobExt))
        }
        return urls
    }

    /// The files to hand to another app for this item: the originals when they still
    /// exist, otherwise the kept copy under its original name. Empty for text and links.
    nonisolated func exportURLs(for item: DropbiteItem) -> [URL] {
        let fileManager = FileManager.default
        switch item.kind {
        case .text, .link:
            return []
        case .image:
            guard let hash = item.blobHash,
                  let url = blobs.exportURL(hash: hash, ext: item.blobExt, preferredName: item.title) else { return [] }
            return [url]
        case .screenshot, .recording, .file:
            let existing = item.filePaths.filter { fileManager.fileExists(atPath: $0) }
            if existing.count == item.filePaths.count, !existing.isEmpty {
                return existing.map { URL(fileURLWithPath: $0) }
            }
            if let hash = item.blobHash,
               let url = blobs.exportURL(hash: hash, ext: item.blobExt, preferredName: item.title) {
                return [url]
            }
            return existing.map { URL(fileURLWithPath: $0) }
        }
    }

    func thumbnail(for item: DropbiteItem) async -> NSImage? {
        await thumbnails.thumbnail(for: candidateURLs(for: item))
    }

    func cachedThumbnail(for item: DropbiteItem) -> NSImage? {
        thumbnails.cachedImage(for: candidateURLs(for: item))
    }
}

/// Something dropped onto Dropbite.
struct DropPayload: Sendable {
    let content: ClipboardContent
}

/// Converts pasteboard image data to PNG for the blob store.
enum ImageEncoding {
    struct Encoded: Sendable {
        let data: Data
        let pixelWidth: Int
        let pixelHeight: Int
    }

    private static let pngSignature = Data([0x89, 0x50, 0x4E, 0x47])

    /// Returns PNG data no larger than `maxBytes`. Larger images are scaled down to a
    /// preview, so that one huge copy cannot fill the disk.
    static func pngForStorage(_ data: Data, maxBytes: Int) -> Encoded? {
        guard let bitmap = NSBitmapImageRep(data: data) else { return nil }
        let png: Data
        if data.prefix(4) == pngSignature {
            png = data
        } else if let converted = bitmap.representation(using: .png, properties: [:]) {
            png = converted
        } else {
            return nil
        }
        if png.count <= maxBytes {
            return Encoded(data: png, pixelWidth: bitmap.pixelsWide, pixelHeight: bitmap.pixelsHigh)
        }
        return downscaled(bitmap, maxDimension: 1_600)
    }

    private static func downscaled(_ bitmap: NSBitmapImageRep, maxDimension: CGFloat) -> Encoded? {
        guard let source = bitmap.cgImage else { return nil }
        let scale = min(1, maxDimension / CGFloat(max(source.width, source.height)))
        let width = max(1, Int(CGFloat(source.width) * scale))
        let height = max(1, Int(CGFloat(source.height) * scale))
        guard let context = CGContext(
            data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        context.interpolationQuality = .high
        context.draw(source, in: CGRect(x: 0, y: 0, width: width, height: height))
        guard let scaled = context.makeImage(),
              let data = NSBitmapImageRep(cgImage: scaled).representation(using: .png, properties: [:]) else { return nil }
        return Encoded(data: data, pixelWidth: width, pixelHeight: height)
    }
}
