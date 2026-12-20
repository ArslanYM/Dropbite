import XCTest
@testable import Dropbite

/// Tests for full-text search over clipboard text and screenshot OCR text, and its ranking.
final class SearchTests: XCTestCase {
    private let base = Date(timeIntervalSince1970: 1_800_000_000)

    private func makeStore() async throws -> (store: ItemStore, ids: [String: Int64]) {
        let store = try ItemStore(url: nil)
        var ids: [String: Int64] = [:]

        func clip(_ key: String, _ text: String, minutes: Double) async throws {
            let new = NewItem(
                source: .clipboard, kind: .text, title: ItemPresentation.title(forText: text), text: text,
                contentHash: Hashing.sha256(text), createdAt: base.addingTimeInterval(minutes * 60))
            ids[key] = try await store.upsert(new, onConflict: .bump)!.item.id
        }
        func shot(_ key: String, ocr: String, minutes: Double) async throws {
            let name = "Screenshot \(key).png"
            let new = NewItem(
                source: .screenshot, kind: .screenshot, title: name, filePaths: ["/tmp/\(name)"],
                contentHash: Hashing.sha256(name), createdAt: base.addingTimeInterval(minutes * 60))
            let id = try await store.upsert(new, onConflict: .ignore)!.item.id
            try await store.setOCRText(id: id, text: ocr)
            ids[key] = id
        }

        try await clip("oldInvoice", "Invoice 1042 for Acme Corporation", minutes: 0)
        try await shot("receipt", ocr: "Total due\nInvoice number 2210\nThank you", minutes: 10)
        try await clip("recipe", "Crème brûlée: cream, sugar, vanilla", minutes: 20)
        try await shot("error", ocr: "Fatal error: unexpectedly found nil\nThread 1", minutes: 30)
        try await clip("newInvoice", "Please pay invoice 3301 by Friday", minutes: 40)
        return (store, ids)
    }

    func testFindsTextInsideScreenshots() async throws {
        let (store, ids) = try await makeStore()
        let results = try await store.search("unexpectedly").map(\.id)
        XCTAssertEqual(results, [ids["error"]!])
    }

    func testSearchesClipboardTextAndOCRTogether() async throws {
        let (store, ids) = try await makeStore()
        let results = try await store.search("invoice").map(\.id)
        XCTAssertEqual(Set(results), [ids["oldInvoice"]!, ids["receipt"]!, ids["newInvoice"]!])
    }

    func testResultsAreRankedByRecency() async throws {
        let (store, ids) = try await makeStore()
        let results = try await store.search("invoice").map(\.id)
        XCTAssertEqual(results, [ids["newInvoice"]!, ids["receipt"]!, ids["oldInvoice"]!], "Newest match first")
    }

    func testCopyingAgainMovesAMatchToTheTop() async throws {
        let (store, ids) = try await makeStore()
        let text = "Invoice 1042 for Acme Corporation"
        let again = NewItem(
            source: .clipboard, kind: .text, title: text, text: text,
            contentHash: Hashing.sha256(text), createdAt: base.addingTimeInterval(3_600))
        try await store.upsert(again, onConflict: .bump)

        let results = try await store.search("invoice").map(\.id)
        XCTAssertEqual(results.first, ids["oldInvoice"]!)
        XCTAssertEqual(results.count, 3)
    }

    func testPrefixAndMultipleWords() async throws {
        let (store, ids) = try await makeStore()
        var results = try await store.search("unexp").map(\.id)
        XCTAssertEqual(results, [ids["error"]!], "Typing part of a word is enough")

        results = try await store.search("invoice friday").map(\.id)
        XCTAssertEqual(results, [ids["newInvoice"]!], "Every word must match")

        results = try await store.search("invoice banana").map(\.id)
        XCTAssertTrue(results.isEmpty)
    }

    func testSearchIgnoresCaseAndDiacritics() async throws {
        let (store, ids) = try await makeStore()
        var results = try await store.search("ACME").map(\.id)
        XCTAssertEqual(results, [ids["oldInvoice"]!])
        results = try await store.search("creme brulee").map(\.id)
        XCTAssertEqual(results, [ids["recipe"]!])
    }

    func testSearchMatchesFileNames() async throws {
        let (store, ids) = try await makeStore()
        let results = try await store.search("receipt").map(\.id)
        XCTAssertEqual(results, [ids["receipt"]!])
    }

    func testPunctuationAndQuotesDoNotBreakTheQuery() async throws {
        let (store, ids) = try await makeStore()
        for query in ["\"invoice\"", "invoice*", "(invoice)", "inv\"oice", "invoice:"] {
            let results = try await store.search(query)
            XCTAssertFalse(results.isEmpty, "Query \(query) should still find invoices")
        }
        for query in ["\"", "***", "()", "   ", "-", "NOT"] {
            _ = try await store.search(query)
        }
        let results = try await store.search("brûlée:").map(\.id)
        XCTAssertEqual(results, [ids["recipe"]!])
    }

    func testSymbolsFallBackToSubstringMatch() async throws {
        let (store, _) = try await makeStore()
        let text = "let total = items.map { $0.price } => sum"
        let new = NewItem(
            source: .clipboard, kind: .text, title: text, text: text,
            contentHash: Hashing.sha256(text), createdAt: base)
        let id = try await store.upsert(new, onConflict: .bump)!.item.id

        // "=>" contains nothing the tokenizer indexes, so the full-text index cannot answer it.
        XCTAssertNil(ItemStore.ftsQuery(from: "=>"))
        let results = try await store.search("=>").map(\.id)
        XCTAssertEqual(results, [id])
        let percent = try await store.search("%")
        XCTAssertTrue(percent.isEmpty, "A wildcard character must be matched literally")
    }

    func testIndexFollowsUpdatesAndDeletes() async throws {
        let (store, ids) = try await makeStore()
        let errorID = ids["error"]!

        try await store.setOCRText(id: errorID, text: "Build succeeded")
        var results = try await store.search("unexpectedly")
        XCTAssertTrue(results.isEmpty, "Replaced OCR text must leave the index")
        results = try await store.search("succeeded")
        XCTAssertEqual(results.map(\.id), [errorID])

        try await store.delete(ids: [errorID])
        results = try await store.search("succeeded")
        XCTAssertTrue(results.isEmpty, "Deleted items must leave the index")
    }

    func testQueryBuilder() {
        XCTAssertEqual(ItemStore.ftsQuery(from: "hello"), "\"hello\"*")
        XCTAssertEqual(ItemStore.ftsQuery(from: "hello  world"), "\"hello\"* \"world\"*")
        XCTAssertEqual(ItemStore.ftsQuery(from: "say \"hi\""), "\"say\"* \"hi\"*")
        XCTAssertNil(ItemStore.ftsQuery(from: "***"))
        XCTAssertNil(ItemStore.ftsQuery(from: ""))
    }
}
