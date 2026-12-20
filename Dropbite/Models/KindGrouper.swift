import Foundation

/// The groups the Pinned tab is sorted into, in the order they are shown.
enum ShelfGroup: Int, CaseIterable, Sendable {
    case links
    case files
    case images
    case notes
    case screenshots

    var title: String {
        switch self {
        case .links: return L("Links")
        case .files: return L("Files")
        case .images: return L("Images")
        case .notes: return L("Notes")
        case .screenshots: return L("Screenshots")
        }
    }

    init(kind: ItemKind) {
        switch kind {
        case .link: self = .links
        case .file: self = .files
        case .image: self = .images
        case .text: self = .notes
        case .screenshot, .recording: self = .screenshots
        }
    }
}

/// Sorts what the buddy has eaten by what it is, so links end up with links and
/// files with files.
enum KindGrouper {
    /// Groups items (already sorted newest first) by kind. Inside a group the order
    /// stays newest first, except that links to the same site are kept together.
    static func sections(for items: [DropbiteItem]) -> [PanelSection] {
        var grouped: [ShelfGroup: [DropbiteItem]] = [:]
        for item in items {
            grouped[ShelfGroup(kind: item.kind), default: []].append(item)
        }
        return ShelfGroup.allCases.compactMap { group in
            guard var items = grouped[group], !items.isEmpty else { return nil }
            if group == .links { items = bySite(items) }
            return PanelSection(id: "kind-\(group.rawValue)", title: group.title, items: items)
        }
    }

    /// The site a link points to, without a leading "www.".
    static func site(of item: DropbiteItem) -> String {
        let host = URLComponents(string: item.text ?? "")?.host?.lowercased() ?? ""
        return host.hasPrefix("www.") ? String(host.dropFirst(4)) : host
    }

    /// Sites appear in the order of their newest link; each site's links stay newest first.
    private static func bySite(_ links: [DropbiteItem]) -> [DropbiteItem] {
        var order: [String] = []
        var bySite: [String: [DropbiteItem]] = [:]
        for link in links {
            let site = site(of: link)
            if bySite[site] == nil { order.append(site) }
            bySite[site, default: []].append(link)
        }
        return order.flatMap { bySite[$0] ?? [] }
    }
}
