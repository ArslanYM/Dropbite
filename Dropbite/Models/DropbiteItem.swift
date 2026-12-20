import Foundation

/// Where an item came from. This decides which tab it lives in and how it expires.
enum ItemSource: String, CaseIterable, Sendable {
    case screenshot
    case clipboard
    case drop
}

/// What an item contains.
enum ItemKind: String, CaseIterable, Sendable {
    case screenshot
    case recording
    case text
    case link
    case image
    case file

    /// True when the item points at files on disk rather than holding its own content.
    var isFileBacked: Bool {
        self == .screenshot || self == .recording || self == .file
    }
}

/// The tabs of the panel. Each maps to one query in `ItemStore`.
enum PanelTab: Int, CaseIterable, Sendable {
    case screenshots
    case clipboard
    case pinned

    var title: String {
        switch self {
        case .screenshots: return L("Screenshots")
        case .clipboard: return L("Clipboard")
        case .pinned: return L("Pinned")
        }
    }

    var symbolName: String {
        switch self {
        case .screenshots: return "camera.viewfinder"
        case .clipboard: return "doc.on.clipboard"
        case .pinned: return "pin"
        }
    }
}

/// One entry in Dropbite: a screenshot, a clipboard entry, or something dropped onto the panel.
struct DropbiteItem: Identifiable, Hashable, Sendable {
    let id: Int64
    var source: ItemSource
    var kind: ItemKind
    var title: String
    var text: String?
    var filePaths: [String]
    var blobHash: String?
    var blobExt: String?
    var contentHash: String
    var ocrText: String?
    var sourceApp: String?
    var byteSize: Int64
    var isPinned: Bool
    var isMissing: Bool
    var isViewed: Bool
    var createdAt: Date

    /// A file item whose content was also copied into Dropbite's blob store.
    var hasKeptCopy: Bool { kind.isFileBacked && blobHash != nil }

    /// "Keep a copy" is offered for single files that are still on disk and not yet copied.
    var canKeepCopy: Bool {
        kind.isFileBacked && filePaths.count == 1 && blobHash == nil && !isMissing
    }
}

/// The values needed to insert an item. The database assigns the identifier.
struct NewItem: Sendable {
    var source: ItemSource
    var kind: ItemKind
    var title: String
    var text: String? = nil
    var filePaths: [String] = []
    var blobHash: String? = nil
    var blobExt: String? = nil
    var contentHash: String
    var ocrText: String? = nil
    var sourceApp: String? = nil
    var byteSize: Int64 = 0
    var isPinned: Bool = false
    var isViewed: Bool = true
    var createdAt: Date = Date()
}

/// A titled group of items shown in the panel grid.
struct PanelSection: Identifiable, Equatable, Sendable {
    let id: String
    let title: String
    let items: [DropbiteItem]
}
