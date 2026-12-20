import XCTest
@testable import Dropbite

/// Tests for automatic cleanup: expiry times, the history limit, and "Clear Unpinned".
final class ExpiryTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)
    private let day: TimeInterval = 86_400

    private func text(_ value: String, daysAgo: Double, source: ItemSource = .clipboard, pinned: Bool = false) -> NewItem {
        NewItem(
            source: source, kind: .text, title: value, text: value,
            contentHash: Hashing.sha256(value), isPinned: pinned,
            createdAt: now.addingTimeInterval(-daysAgo * day))
    }

    private func screenshot(_ name: String, daysAgo: Double, pinned: Bool = false) -> NewItem {
        NewItem(
            source: .screenshot, kind: .screenshot, title: name, filePaths: ["/tmp/\(name)"],
            contentHash: Hashing.sha256(name), isPinned: pinned,
            createdAt: now.addingTimeInterval(-daysAgo * day))
    }

    func testPolicyDefaults() {
        let policy = ExpiryPolicy()
        XCTAssertEqual(policy.clipboardDays, 7)
        XCTAssertEqual(policy.screenshotDays, 30)
        XCTAssertEqual(ExpiryPolicy.defaultHistoryLimit, 500)
        XCTAssertEqual(policy.clipboardCutoff(now: now), now.addingTimeInterval(-7 * day))
        XCTAssertEqual(policy.screenshotCutoff(now: now), now.addingTimeInterval(-30 * day))
    }

    func testZeroDaysMeansNeverExpire() {
        let policy = ExpiryPolicy(clipboardDays: 0, screenshotDays: 0)
        XCTAssertNil(policy.clipboardLifetime)
        XCTAssertNil(policy.screenshotLifetime)
        XCTAssertNil(policy.clipboardCutoff(now: now))
        XCTAssertNil(policy.screenshotCutoff(now: now))
    }

    func testClipboardAndScreenshotsExpireOnTheirOwnSchedules() async throws {
        let store = try ItemStore(url: nil)
        try await store.upsert(text("fresh clip", daysAgo: 6), onConflict: .bump)
        try await store.upsert(text("old clip", daysAgo: 8), onConflict: .bump)
        try await store.upsert(screenshot("fresh.png", daysAgo: 8), onConflict: .ignore)
        try await store.upsert(screenshot("old.png", daysAgo: 31), onConflict: .ignore)

        let policy = ExpiryPolicy()
        let removed = try await store.deleteExpired(
            now: now, clipboardLifetime: policy.clipboardLifetime, screenshotLifetime: policy.screenshotLifetime)

        XCTAssertEqual(Set(removed.map(\.title)), ["old clip", "old.png"])
        let clips = try await store.items(in: .clipboard).map(\.title)
        XCTAssertEqual(clips, ["fresh clip"])
        let shots = try await store.items(in: .screenshots).map(\.title)
        XCTAssertEqual(shots, ["fresh.png"])
    }

    func testPinnedItemsNeverExpire() async throws {
        let store = try ItemStore(url: nil)
        try await store.upsert(text("pinned clip", daysAgo: 400, pinned: true), onConflict: .bump)
        try await store.upsert(text("dropped file", daysAgo: 400, source: .drop, pinned: true), onConflict: .bump)
        try await store.upsert(screenshot("pinned.png", daysAgo: 400, pinned: true), onConflict: .ignore)

        let removed = try await store.deleteExpired(now: now, clipboardLifetime: day, screenshotLifetime: day)
        XCTAssertTrue(removed.isEmpty)
        let count = try await store.count()
        XCTAssertEqual(count, 3)
    }

    func testUnpinnedDroppedItemsFollowTheClipboardSchedule() async throws {
        let store = try ItemStore(url: nil)
        try await store.upsert(text("unpinned drop", daysAgo: 10, source: .drop), onConflict: .bump)
        let removed = try await store.deleteExpired(now: now, clipboardLifetime: 7 * day, screenshotLifetime: nil)
        XCTAssertEqual(removed.map(\.title), ["unpinned drop"])
    }

    func testNilLifetimeKeepsEverything() async throws {
        let store = try ItemStore(url: nil)
        try await store.upsert(text("ancient", daysAgo: 5_000), onConflict: .bump)
        try await store.upsert(screenshot("ancient.png", daysAgo: 5_000), onConflict: .ignore)
        let removed = try await store.deleteExpired(now: now, clipboardLifetime: nil, screenshotLifetime: nil)
        XCTAssertTrue(removed.isEmpty)
    }

    func testExpiredScreenshotIsNotReindexed() async throws {
        let store = try ItemStore(url: nil)
        try await store.upsert(screenshot("old.png", daysAgo: 40), onConflict: .ignore)
        try await store.deleteExpired(now: now, clipboardLifetime: nil, screenshotLifetime: 30 * day)
        let again = try await store.upsert(screenshot("old.png", daysAgo: 40), onConflict: .ignore)
        XCTAssertNil(again)
    }

    func testHistoryLimitKeepsNewestAndSparesPinned() async throws {
        let store = try ItemStore(url: nil)
        for index in 0..<10 {
            try await store.upsert(text("clip \(index)", daysAgo: Double(10 - index)), onConflict: .bump)
        }
        // The oldest entry is pinned, and screenshots do not count toward the clipboard limit.
        try await store.upsert(text("keeper", daysAgo: 100, pinned: true), onConflict: .bump)
        try await store.upsert(screenshot("shot.png", daysAgo: 20), onConflict: .ignore)

        let removed = try await store.trimClipboard(limit: 3)
        XCTAssertEqual(removed.count, 7)

        let clips = try await store.items(in: .clipboard).map(\.title)
        XCTAssertEqual(clips, ["clip 9", "clip 8", "clip 7", "keeper"])
        let shots = try await store.items(in: .screenshots).count
        XCTAssertEqual(shots, 1)
    }

    func testClearUnpinnedKeepsPinnedItems() async throws {
        let store = try ItemStore(url: nil)
        try await store.upsert(text("a", daysAgo: 1), onConflict: .bump)
        try await store.upsert(screenshot("b.png", daysAgo: 1), onConflict: .ignore)
        try await store.upsert(text("c", daysAgo: 1, pinned: true), onConflict: .bump)

        let removed = try await store.deleteAllUnpinned()
        XCTAssertEqual(removed.count, 2)
        let left = try await store.items(in: .pinned).map(\.title)
        XCTAssertEqual(left, ["c"])
    }

    func testDayGrouping() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        calendar.firstWeekday = 2 // Monday
        // Thursday 17 December 2026, 12:00 UTC.
        let now = calendar.date(from: DateComponents(year: 2026, month: 12, day: 17, hour: 12))!
        func date(day: Int, hour: Int) -> Date {
            calendar.date(from: DateComponents(year: 2026, month: 12, day: day, hour: hour))!
        }

        XCTAssertEqual(DayGrouper.bucket(for: date(day: 17, hour: 1), now: now, calendar: calendar), .today)
        XCTAssertEqual(DayGrouper.bucket(for: date(day: 16, hour: 23), now: now, calendar: calendar), .yesterday)
        XCTAssertEqual(DayGrouper.bucket(for: date(day: 14, hour: 9), now: now, calendar: calendar), .earlierThisWeek)
        XCTAssertEqual(DayGrouper.bucket(for: date(day: 13, hour: 9), now: now, calendar: calendar), .earlier)
        XCTAssertEqual(DayGrouper.bucket(for: date(day: 1, hour: 9), now: now, calendar: calendar), .earlier)
    }
}
