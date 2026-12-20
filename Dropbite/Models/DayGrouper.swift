import Foundation

/// The day groups used by the inbox.
enum DayBucket: Int, CaseIterable, Sendable {
    case today
    case yesterday
    case earlierThisWeek
    case earlier

    var title: String {
        switch self {
        case .today: return L("Today")
        case .yesterday: return L("Yesterday")
        case .earlierThisWeek: return L("Earlier this week")
        case .earlier: return L("Earlier")
        }
    }
}

enum DayGrouper {
    static func bucket(for date: Date, now: Date, calendar: Calendar = .current) -> DayBucket {
        if date >= now || calendar.isDate(date, inSameDayAs: now) {
            return .today
        }
        if let yesterday = calendar.date(byAdding: .day, value: -1, to: now),
           calendar.isDate(date, inSameDayAs: yesterday) {
            return .yesterday
        }
        if calendar.isDate(date, equalTo: now, toGranularity: .weekOfYear) {
            return .earlierThisWeek
        }
        return .earlier
    }

    /// Groups items (already sorted newest first) into day sections, keeping their order.
    static func sections(for items: [DropbiteItem], now: Date, calendar: Calendar = .current) -> [PanelSection] {
        var grouped: [DayBucket: [DropbiteItem]] = [:]
        for item in items {
            grouped[bucket(for: item.createdAt, now: now, calendar: calendar), default: []].append(item)
        }
        return DayBucket.allCases.compactMap { bucket in
            guard let items = grouped[bucket], !items.isEmpty else { return nil }
            return PanelSection(id: "day-\(bucket.rawValue)", title: bucket.title, items: items)
        }
    }
}
