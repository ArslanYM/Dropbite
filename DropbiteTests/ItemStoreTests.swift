import XCTest
@testable import Dropbite

/// Tests for the database: inserting, de-duplicating, pinning, deleting and persistence.
final class ItemStoreTests: XCTestCase {
    private func makeStore() throws -> ItemStore {
        try ItemStore(url: nil)
    }

    private func clipboardText(_ text: String, at date: Date = Date()) -> NewItem {
        NewItem(
            source: .clipboard, kind: .text, title: text, text: text,
            contentHash: Hashing.sha256("text:" + text), createdAt: date)
    }

    private func screenshot(_ name: String, at date: Date = Date(), viewed: Bool = true) -> NewItem {
        let path = "/tmp/dropbite-tests/\(name)"
        return NewItem(
            source: .screenshot, kind: .screenshot, title: name, filePaths: [path],
            contentHash: Hashing.sha256(path), isViewed: viewed, createdAt: date)
    }

    func testInsertAndReadBack() async throws {
        let store = try makeStore()
        let date = Date(timeIntervalSince1970: 1_800_000_000)
        var new = clipboardText("hello world", at: date)
        new.sourceApp = "Notes"
        new.byteSize = 11

        let result = try await store.upsert(new, onConflict: .bump)
        let item = try XCTUnwrap(result?.item)
        XCTAssertEqual(result?.inserted, true)
        XCTAssertEqual(item.kind, .text)
        XCTAssertEqual(item.source, .clipboard)
        XCTAssertEqual(item.text, "hello world")
        XCTAssertEqual(item.sourceApp, "Notes")
        XCTAssertEqual(item.byteSize, 11)
        XCTAssertEqual(item.createdAt, date)
        XCTAssertFalse(item.isPinned)
        XCTAssertFalse(item.isMissing)

        let fetched = try await store.item(id: item.id)
        XCTAssertEqual(fetched, item)
    }

    func testMultipleFilePathsRoundTrip() async throws {
        let store = try makeStore()
        let paths = ["/tmp/a.txt", "/tmp/folder/b c.pdf"]
        let new = NewItem(
            source: .clipboard, kind: .file, title: "2 files", filePaths: paths,
            contentHash: Hashing.sha256(paths.joined(separator: "\n")))
        let item = try await store.upsert(new, onConflict: .bump)?.item
        XCTAssertEqual(item?.filePaths, paths)
    }

    func testDuplicateClipboardContentMovesToTopInsteadOfDuplicating() async throws {
        let store = try makeStore()
        let base = Date(timeIntervalSince1970: 1_800_000_000)
        try await store.upsert(clipboardText("first", at: base), onConflict: .bump)
        try await store.upsert(clipboardText("second", at: base.addingTimeInterval(10)), onConflict: .bump)

        let again = try await store.upsert(clipboardText("first", at: base.addingTimeInterval(20)), onConflict: .bump)
        XCTAssertEqual(again?.inserted, false)

        let items = try await store.items(in: .clipboard)
        XCTAssertEqual(items.map(\.text), ["first", "second"])
        let count = try await store.count()
        XCTAssertEqual(count, 2)
    }

    func testIgnorePolicyLeavesExistingItemUntouched() async throws {
        let store = try makeStore()
        let base = Date(timeIntervalSince1970: 1_800_000_000)
        try await store.upsert(screenshot("a.png", at: base), onConflict: .ignore)
        let again = try await store.upsert(screenshot("a.png", at: base.addingTimeInterval(500)), onConflict: .ignore)
        XCTAssertEqual(again?.inserted, false)
        XCTAssertEqual(again?.item.createdAt, base)
    }

    func testSameContentInDifferentSourcesIsKeptSeparately() async throws {
        let store = try makeStore()
        try await store.upsert(clipboardText("shared"), onConflict: .bump)
        var dropped = clipboardText("shared")
        dropped.source = .drop
        dropped.isPinned = true
        let result = try await store.upsert(dropped, onConflict: .bump)
        XCTAssertEqual(result?.inserted, true)
        let count = try await store.count()
        XCTAssertEqual(count, 2)
    }

    func testTabsShowTheRightItems() async throws {
        let store = try makeStore()
        let shot = try await store.upsert(screenshot("shot.png"), onConflict: .ignore)!.item
        let copied = try await store.upsert(clipboardText("copied"), onConflict: .bump)!.item
        var dropped = clipboardText("dropped")
        dropped.source = .drop
        dropped.isPinned = true
        let pinnedDrop = try await store.upsert(dropped, onConflict: .bump)!.item

        var ids = try await store.items(in: .screenshots).map(\.id)
        XCTAssertEqual(ids, [shot.id])
        ids = try await store.items(in: .clipboard).map(\.id)
        XCTAssertEqual(ids, [copied.id])
        ids = try await store.items(in: .pinned).map(\.id)
        XCTAssertEqual(ids, [pinnedDrop.id])

        try await store.setPinned(ids: [shot.id, copied.id], pinned: true)
        let pinned = try await store.items(in: .pinned).map(\.id)
        XCTAssertEqual(Set(pinned), [shot.id, copied.id, pinnedDrop.id])
        // Pinning does not take a clipboard entry out of its own tab.
        ids = try await store.items(in: .clipboard).map(\.id)
        XCTAssertEqual(ids, [copied.id])
    }

    func testDeleteReturnsDeletedItems() async throws {
        let store = try makeStore()
        let item = try await store.upsert(clipboardText("bye"), onConflict: .bump)!.item
        let deleted = try await store.delete(ids: [item.id])
        XCTAssertEqual(deleted.map(\.id), [item.id])
        let remaining = try await store.count()
        XCTAssertEqual(remaining, 0)
    }

    func testRemovedScreenshotIsNotIndexedAgain() async throws {
        let store = try makeStore()
        let item = try await store.upsert(screenshot("gone.png"), onConflict: .ignore)!.item
        try await store.delete(ids: [item.id])

        let again = try await store.upsert(screenshot("gone.png"), onConflict: .ignore)
        XCTAssertNil(again, "A screenshot the user removed must not come back on the next folder scan")

        try await store.pruneDismissed(olderThan: Date().addingTimeInterval(60))
        let afterPrune = try await store.upsert(screenshot("gone.png"), onConflict: .ignore)
        XCTAssertEqual(afterPrune?.inserted, true)
    }

    func testMissingFlagAndKeptCopy() async throws {
        let store = try makeStore()
        let item = try await store.upsert(screenshot("s.png"), onConflict: .ignore)!.item

        try await store.setMissing(id: item.id, missing: true)
        var fetched = try await store.item(id: item.id)
        XCTAssertEqual(fetched?.isMissing, true)

        try await store.setBlob(id: item.id, hash: "abc123", ext: "png")
        fetched = try await store.item(id: item.id)
        XCTAssertEqual(fetched?.blobHash, "abc123")
        XCTAssertEqual(fetched?.hasKeptCopy, true)
        XCTAssertEqual(fetched?.isMissing, false, "An item with a kept copy is usable again")

        var referenced = try await store.isBlobReferenced(hash: "abc123")
        XCTAssertTrue(referenced)
        referenced = try await store.isBlobReferenced(hash: "other")
        XCTAssertFalse(referenced)

        let entries = try await store.fileEntries()
        XCTAssertEqual(entries.count, 1)
        XCTAssertEqual(entries.first?.hasKeptCopy, true)
    }

    func testUnviewedScreenshotCount() async throws {
        let store = try makeStore()
        try await store.upsert(screenshot("old.png", viewed: true), onConflict: .ignore)
        try await store.upsert(screenshot("new1.png", viewed: false), onConflict: .ignore)
        try await store.upsert(screenshot("new2.png", viewed: false), onConflict: .ignore)

        var count = try await store.unviewedScreenshotCount()
        XCTAssertEqual(count, 2)
        try await store.markAllScreenshotsViewed()
        count = try await store.unviewedScreenshotCount()
        XCTAssertEqual(count, 0)
    }

    func testScreenshotsAwaitingOCR() async throws {
        let store = try makeStore()
        let first = try await store.upsert(screenshot("a.png"), onConflict: .ignore)!.item
        let second = try await store.upsert(screenshot("b.png"), onConflict: .ignore)!.item

        // An empty string means "recognized, no text found" and is not retried.
        try await store.setOCRText(id: first.id, text: "")
        let pending = try await store.screenshotsAwaitingOCR().map(\.id)
        XCTAssertEqual(pending, [second.id])
    }

    func testDataPersistsAcrossReopen() async throws {
        let paths = AppPaths.temporary()
        try paths.createDirectories()
        defer { try? FileManager.default.removeItem(at: paths.supportDirectory.deletingLastPathComponent()) }

        var itemID: Int64 = 0
        do {
            let store = try ItemStore(url: paths.databaseURL)
            let item = try await store.upsert(clipboardText("persist me"), onConflict: .bump)!.item
            try await store.setPinned(ids: [item.id], pinned: true)
            try await store.setOCRText(id: item.id, text: "recognized words")
            itemID = item.id
        }

        let reopened = try ItemStore(url: paths.databaseURL)
        let item = try await reopened.item(id: itemID)
        XCTAssertEqual(item?.text, "persist me")
        XCTAssertEqual(item?.isPinned, true)
        XCTAssertEqual(item?.ocrText, "recognized words")
        let found = try await reopened.search("recognized").map(\.id)
        XCTAssertEqual(found, [itemID], "The full-text index must persist too")
    }

    func testMigrationIsIdempotent() throws {
        let database = try SQLiteDatabase(path: ":memory:")
        try Schema.migrate(database)
        try Schema.migrate(database)
        let version = try database.query("PRAGMA user_version").first?.int(0)
        XCTAssertEqual(version, Int64(Schema.migrations.count))
    }

    func testTransactionRollsBackOnError() throws {
        let database = try SQLiteDatabase(path: ":memory:")
        try database.executeScript("CREATE TABLE t (value INTEGER)")
        struct Failure: Error {}
        XCTAssertThrowsError(try database.transaction {
            try database.execute("INSERT INTO t (value) VALUES (?)", [.integer(1)])
            throw Failure()
        })
        let count = try database.query("SELECT COUNT(*) FROM t").first?.int(0)
        XCTAssertEqual(count, 0)
    }
}
