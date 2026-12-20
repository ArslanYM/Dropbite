import Foundation

/// How long unpinned entries are kept. A value of zero days means "never expire".
struct ExpiryPolicy: Equatable, Sendable {
    static let defaultClipboardDays = 7
    static let defaultScreenshotDays = 30
    static let defaultHistoryLimit = 500

    var clipboardDays: Int = ExpiryPolicy.defaultClipboardDays
    var screenshotDays: Int = ExpiryPolicy.defaultScreenshotDays

    var clipboardLifetime: TimeInterval? { Self.lifetime(days: clipboardDays) }
    var screenshotLifetime: TimeInterval? { Self.lifetime(days: screenshotDays) }

    /// Clipboard entries created before this date are expired. Nil when they never expire.
    func clipboardCutoff(now: Date) -> Date? {
        clipboardLifetime.map { now.addingTimeInterval(-$0) }
    }

    /// Screenshot entries created before this date are expired. Nil when they never expire.
    func screenshotCutoff(now: Date) -> Date? {
        screenshotLifetime.map { now.addingTimeInterval(-$0) }
    }

    static func lifetime(days: Int) -> TimeInterval? {
        days > 0 ? TimeInterval(days) * 86_400 : nil
    }
}
