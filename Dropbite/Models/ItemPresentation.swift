import Foundation

/// How an item is described in the UI and to VoiceOver. Pure functions, no I/O.
enum ItemPresentation {
    /// The first non-empty line of some text, shortened to fit a caption.
    static func title(forText text: String, maxLength: Int = 80) -> String {
        let firstLine = text
            .split(whereSeparator: \.isNewline)
            .lazy
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .first { !$0.isEmpty } ?? ""
        if firstLine.count <= maxLength { return firstLine }
        return String(firstLine.prefix(maxLength)) + "…"
    }

    /// The main caption under a card.
    static func caption(for item: DropbiteItem, now: Date = Date(), calendar: Calendar = .current) -> String {
        switch item.kind {
        case .screenshot, .recording:
            return timestamp(for: item.createdAt, now: now, calendar: calendar)
        case .link:
            return URLComponents(string: item.text ?? "")?.host ?? item.title
        case .text, .image, .file:
            return item.title
        }
    }

    /// The secondary caption under a card.
    static func detail(for item: DropbiteItem, now: Date = Date(), calendar: Calendar = .current) -> String {
        if item.isMissing { return L("Original file is missing") }
        switch item.kind {
        case .screenshot:
            return L("Screenshot")
        case .recording:
            return L("Screen recording")
        case .image:
            return joined(item.sourceApp, item.text)
        case .file:
            let folder = item.filePaths.first.map { ($0 as NSString).deletingLastPathComponent }
            let location = folder.map { ($0 as NSString).abbreviatingWithTildeInPath }
            return item.hasKeptCopy ? joined(L("Copy kept"), location) : (location ?? "")
        case .text, .link:
            return joined(item.sourceApp, timestamp(for: item.createdAt, now: now, calendar: calendar))
        }
    }

    /// What VoiceOver reads for a card.
    static func accessibilityLabel(for item: DropbiteItem, now: Date = Date()) -> String {
        var parts: [String] = []
        switch item.kind {
        case .screenshot: parts.append(L("Screenshot"))
        case .recording: parts.append(L("Screen recording"))
        case .text: parts.append(L("Text"))
        case .link: parts.append(L("Link"))
        case .image: parts.append(L("Image"))
        case .file: parts.append(L("File"))
        }
        parts.append(item.title)
        parts.append(timestamp(for: item.createdAt, now: now, calendar: .current))
        if item.isPinned { parts.append(L("Pinned")) }
        if item.isMissing { parts.append(L("Original file is missing")) }
        return parts.filter { !$0.isEmpty }.joined(separator: ", ")
    }

    /// The time for today, "Yesterday" plus the time, or the date and time for anything older.
    static func timestamp(for date: Date, now: Date, calendar: Calendar) -> String {
        let time = DateFormatter.localizedString(from: date, dateStyle: .none, timeStyle: .short)
        switch DayGrouper.bucket(for: date, now: now, calendar: calendar) {
        case .today:
            return time
        case .yesterday:
            return L("Yesterday, %@", time)
        case .earlierThisWeek, .earlier:
            return DateFormatter.localizedString(from: date, dateStyle: .medium, timeStyle: .short)
        }
    }

    private static func joined(_ parts: String?...) -> String {
        parts.compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · ")
    }
}
