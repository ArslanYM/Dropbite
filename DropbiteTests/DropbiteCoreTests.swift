import AppKit
import XCTest
@testable import Dropbite

/// End-to-end tests that run the real services against temporary folders:
/// folder watching, indexing, OCR, search, clipboard and drop ingestion, and cleanup.
@MainActor
final class DropbiteCoreTests: XCTestCase {
    private var paths: AppPaths!
    private var defaultsName: String!
    private var settings: AppSettings!
    private var core: DropbiteCore!
    private var folder: URL!

    override func setUp() async throws {
        paths = AppPaths.temporary()
        defaultsName = "dropbite-tests-\(UUID().uuidString)"
        settings = AppSettings(defaults: UserDefaults(suiteName: defaultsName)!)
        core = try DropbiteCore(paths: paths, settings: settings)
        folder = paths.supportDirectory.deletingLastPathComponent().appendingPathComponent("Screenshots", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    }

    override func tearDown() async throws {
        core = nil
        UserDefaults().removePersistentDomain(forName: defaultsName)
        try? FileManager.default.removeItem(at: paths.supportDirectory.deletingLastPathComponent())
    }

    // MARK: - Helpers

    /// Renders text into a PNG, like a screenshot of a document.
    private func writeImage(text: String, to url: URL) throws {
        let width = 1_000, height = 320
        let rep = try XCTUnwrap(NSBitmapImageRep(
            bitmapDataPlanes: nil, pixelsWide: width, pixelsHigh: height, bitsPerSample: 8, samplesPerPixel: 4,
            hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0))
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
        NSColor.white.setFill()
        NSRect(x: 0, y: 0, width: width, height: height).fill()
        (text as NSString).draw(
            at: NSPoint(x: 40, y: 120),
            withAttributes: [.font: NSFont.systemFont(ofSize: 56, weight: .medium), .foregroundColor: NSColor.black])
        NSGraphicsContext.restoreGraphicsState()
        try XCTUnwrap(rep.representation(using: .png, properties: [:])).write(to: url)
    }

    private func screenshotFile(_ name: String, createdAt: Date = Date()) -> ScreenshotFile {
        ScreenshotFile(url: folder.appendingPathComponent(name), kind: .screenshot, createdAt: createdAt, byteSize: 0)
    }

    private func waitUntil(timeout: TimeInterval = 30, _ condition: () async throws -> Bool) async throws {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if try await condition() { return }
            try await Task.sleep(nanoseconds: 100_000_000)
        }
        XCTFail("Timed out waiting for a condition")
    }

    // MARK: - Screenshots

    func testNewScreenshotIsIndexedAndItsTextIsSearchable() async throws {
        let name = "Screenshot 2026-12-20 at 10.30.12.png"
        let url = folder.appendingPathComponent(name)
        try writeImage(text: "Quarterly budget 48213", to: url)

        var announced: [DropbiteItem] = []
        core.onNewScreenshot = { announced.append($0) }
        await core.handleScreenshotScan(.init(folder: folder, files: [screenshotFile(name)], isInitial: false))

        let items = try await core.store.items(in: .screenshots)
        XCTAssertEqual(items.map(\.title), [name])
        XCTAssertEqual(items.first?.filePaths, [url.path])
        XCTAssertEqual(announced.map(\.title), [name])
        XCTAssertEqual(core.unviewedCount, 1, "A new screenshot shows up in the menu bar badge")

        try await waitUntil { try await !self.core.store.search("48213").isEmpty }
        let found = try await core.store.search("budget")
        XCTAssertEqual(found.map(\.title), [name], "Text inside the screenshot must be searchable")

        // Opening the panel clears the badge.
        let newIDs = await core.consumeUnviewedScreenshots()
        XCTAssertEqual(newIDs, Set(items.map(\.id)))
        XCTAssertEqual(core.unviewedCount, 0)

        XCTAssertTrue(FileManager.default.fileExists(atPath: url.path), "The original file is never touched")
    }

    func testRescanDoesNotDuplicateAndInitialScanIsNotMarkedNew() async throws {
        let name = "Screenshot 2026-12-20 at 11.00.00.png"
        try writeImage(text: "hello", to: folder.appendingPathComponent(name))
        let scan = ScreenshotWatcher.Scan(folder: folder, files: [screenshotFile(name)], isInitial: true)
        await core.handleScreenshotScan(scan)
        await core.handleScreenshotScan(.init(folder: folder, files: scan.files, isInitial: false))

        let count = try await core.store.count()
        XCTAssertEqual(count, 1)
        XCTAssertEqual(core.unviewedCount, 0, "Screenshots that existed at launch are not counted as new")
    }

    func testInitialScanSkipsScreenshotsOlderThanTheExpiryWindow() async throws {
        let recent = "Screenshot 2026-12-19 at 09.00.00.png"
        let ancient = "Screenshot 2024-01-01 at 09.00.00.png"
        for name in [recent, ancient] {
            try writeImage(text: "x", to: folder.appendingPathComponent(name))
        }
        let files = [
            screenshotFile(recent, createdAt: Date().addingTimeInterval(-86_400)),
            screenshotFile(ancient, createdAt: Date().addingTimeInterval(-90 * 86_400)),
        ]
        await core.handleScreenshotScan(.init(folder: folder, files: files, isInitial: true))
        let titles = try await core.store.items(in: .screenshots).map(\.title)
        XCTAssertEqual(titles, [recent])
    }

    func testDeletedOriginalIsMarkedMissingAndCanBeRemoved() async throws {
        let name = "Screenshot 2026-12-20 at 12.00.00.png"
        let url = folder.appendingPathComponent(name)
        try writeImage(text: "temporary", to: url)
        await core.handleScreenshotScan(.init(folder: folder, files: [screenshotFile(name)], isInitial: false))

        try FileManager.default.removeItem(at: url)
        await core.handleScreenshotScan(.init(folder: folder, files: [], isInitial: false))

        var items = try await core.store.items(in: .screenshots)
        XCTAssertEqual(items.first?.isMissing, true)

        await core.remove(items)
        items = try await core.store.items(in: .screenshots)
        XCTAssertTrue(items.isEmpty)
    }

    func testWatcherReportsNewScreenshotsInTheFolder() async throws {
        let watcher = ScreenshotWatcher()
        let scans = Collector<ScreenshotWatcher.Scan>()
        watcher.onScan = { scans.append($0) }
        watcher.start(folder: folder)
        defer { watcher.stop() }

        try await waitUntil { scans.values.contains { $0.isInitial } }
        XCTAssertEqual(scans.values.first?.files.count, 0)

        let name = "Screenshot 2026-12-20 at 13.00.00.png"
        try writeImage(text: "watch me", to: folder.appendingPathComponent(name))
        try Data("not a screenshot".utf8).write(to: folder.appendingPathComponent("notes.txt"))

        try await waitUntil { scans.values.contains { !$0.isInitial && !$0.files.isEmpty } }
        let last = try XCTUnwrap(scans.values.last)
        XCTAssertEqual(last.files.map(\.url.lastPathComponent), [name])
        XCTAssertEqual(last.files.first?.kind, .screenshot)
    }

    func testUnreadableFolderIsReported() async throws {
        let watcher = ScreenshotWatcher()
        let readable = Collector<Bool>()
        watcher.onReadabilityChange = { _, isReadable in readable.append(isReadable) }
        watcher.start(folder: folder.appendingPathComponent("does-not-exist", isDirectory: true))
        defer { watcher.stop() }
        try await waitUntil { !readable.values.isEmpty }
        XCTAssertEqual(readable.values.first, false)
    }

    // MARK: - Clipboard

    func testClipboardTextIsStoredOnceAndRecopyingMovesItToTheTop() async throws {
        var snapshot = ClipboardSnapshot(types: [])
        snapshot.sourceAppName = "Notes"
        for text in ["alpha", "beta", "alpha"] {
            snapshot.string = text
            await core.ingestClipboard(snapshot)
        }
        let items = try await core.store.items(in: .clipboard)
        XCTAssertEqual(items.map(\.text), ["alpha", "beta"])
        XCTAssertEqual(items.first?.sourceApp, "Notes")

        let sections = await core.loadSections(tab: .clipboard, query: "")
        XCTAssertEqual(sections.first?.title, DayBucket.today.title)
        let results = await core.loadSections(tab: .screenshots, query: "bet")
        XCTAssertEqual(results.first?.items.map(\.text), ["beta"], "Search covers every tab")
    }

    func testClipboardHistoryLimitIsEnforcedAndBlobsAreCleanedUp() async throws {
        settings.historyLimit = 2
        var image = ClipboardSnapshot(types: [])
        let imageURL = folder.appendingPathComponent("source.png")
        try writeImage(text: "pixels", to: imageURL)
        image.imageData = try Data(contentsOf: imageURL)
        await core.ingestClipboard(image)

        let stored = try await core.store.items(in: .clipboard)
        let blobHash = try XCTUnwrap(stored.first?.blobHash)
        XCTAssertEqual(stored.first?.kind, .image)
        XCTAssertTrue(core.blobs.exists(hash: blobHash, ext: "png"))
        XCTAssertEqual(blobHash, Hashing.sha256(try Data(contentsOf: imageURL)), "Blobs are named by content hash")

        var snapshot = ClipboardSnapshot(types: [])
        for text in ["one", "two"] {
            snapshot.string = text
            await core.ingestClipboard(snapshot)
        }
        let items = try await core.store.items(in: .clipboard)
        XCTAssertEqual(items.map(\.text), ["two", "one"])
        try await waitUntil { !self.core.blobs.exists(hash: blobHash, ext: "png") }
    }

    func testOversizedImageIsStoredAsReducedPreview() throws {
        let url = folder.appendingPathComponent("big.png")
        try writeImage(text: "large", to: url)
        let data = try Data(contentsOf: url)
        let full = try XCTUnwrap(ImageEncoding.pngForStorage(data, maxBytes: data.count))
        XCTAssertEqual(full.data, data)
        XCTAssertEqual(full.pixelWidth, 1_000)

        let reduced = try XCTUnwrap(ImageEncoding.pngForStorage(data, maxBytes: 1_000))
        XCTAssertNotEqual(reduced.data, data)
        XCTAssertLessThanOrEqual(max(reduced.pixelWidth, reduced.pixelHeight), 1_600)
    }

    // MARK: - Drops, pinning, copies

    func testDroppedFilesArePinnedLinksAndKeepACopySurvivesDeletion() async throws {
        let file = folder.appendingPathComponent("report.txt")
        try Data("quarterly numbers".utf8).write(to: file)
        await core.ingestDrop([
            DropPayload(content: .files([file])),
            DropPayload(content: .text("a dropped note")),
            DropPayload(content: .link("https://example.com")),
        ])

        var pinned = try await core.store.items(in: .pinned)
        XCTAssertEqual(pinned.count, 3)
        XCTAssertTrue(pinned.allSatisfy(\.isPinned))
        var item = try XCTUnwrap(pinned.first { $0.kind == .file })
        XCTAssertNil(item.blobHash, "Dropped files are stored as links by default")
        XCTAssertEqual(core.exportURLs(for: item), [file])

        let kept = await core.keepCopy(of: item)
        XCTAssertTrue(kept)
        XCTAssertTrue(FileManager.default.fileExists(atPath: file.path), "Keeping a copy never moves the original")

        // The original goes away; the item stays usable through the copy, under its own name.
        try FileManager.default.removeItem(at: file)
        _ = await core.reconcileMissingFiles()
        pinned = try await core.store.items(in: .pinned)
        item = try XCTUnwrap(pinned.first { $0.kind == .file })
        XCTAssertFalse(item.isMissing)
        let exported = try XCTUnwrap(core.exportURLs(for: item).first)
        XCTAssertEqual(exported.lastPathComponent, "report.txt")
        XCTAssertEqual(try Data(contentsOf: exported), Data("quarterly numbers".utf8))
    }

    func testPinnedItemsSurviveCleanupAndClearUnpinned() async throws {
        settings.clipboardExpiryDays = 7
        let old = Date().addingTimeInterval(-30 * 86_400)
        for (text, pinned) in [("keep", true), ("expire", false)] {
            let new = NewItem(
                source: .clipboard, kind: .text, title: text, text: text,
                contentHash: Hashing.sha256(text), isPinned: pinned, createdAt: old)
            try await core.store.upsert(new, onConflict: .bump)
        }
        await core.runCleanup()
        var texts = try await core.store.items(in: .clipboard).map(\.text)
        XCTAssertEqual(texts, ["keep"])

        var snapshot = ClipboardSnapshot(types: [])
        snapshot.string = "fresh"
        await core.ingestClipboard(snapshot)
        await core.clearUnpinned()
        texts = try await core.store.items(in: .clipboard).map(\.text)
        XCTAssertEqual(texts, ["keep"])
    }

    // MARK: - Copying out

    func testCopyingItemsWritesThemToThePasteboard() async throws {
        let pasteboard = NSPasteboard.withUniqueName()
        defer { pasteboard.releaseGlobally() }

        var snapshot = ClipboardSnapshot(types: [])
        for text in ["first line", "second line"] {
            snapshot.string = text
            await core.ingestClipboard(snapshot)
        }
        let texts = try await core.store.items(in: .clipboard)
        var written = await PasteService.write(texts.reversed(), core: core, to: pasteboard)
        XCTAssertTrue(written)
        XCTAssertEqual(pasteboard.string(forType: .string), "first line\nsecond line")

        let file = folder.appendingPathComponent("drag-me.txt")
        try Data("contents".utf8).write(to: file)
        await core.ingestDrop([DropPayload(content: .files([file]))])
        let pinned = try await core.store.items(in: .pinned)
        written = await PasteService.write(pinned, core: core, to: pasteboard)
        XCTAssertTrue(written)
        let urls = pasteboard.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL]
        XCTAssertEqual(urls?.map(\.path), [file.path], "Files are copied as file references, like in Finder")
    }
}

/// A thread-safe list, for callbacks that arrive on background queues.
private final class Collector<Value>: @unchecked Sendable {
    private let lock = NSLock()
    private var storage: [Value] = []

    var values: [Value] {
        lock.lock()
        defer { lock.unlock() }
        return storage
    }

    func append(_ value: Value) {
        lock.lock()
        storage.append(value)
        lock.unlock()
    }
}
