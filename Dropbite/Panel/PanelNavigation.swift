import AppKit

/// Layout constants shared by the panel window and its views.
enum PanelMetrics {
    static let width: CGFloat = 780
    static let height: CGFloat = 600
    static let columns = 4
    static let gridSpacing: CGFloat = 12
    static let horizontalPadding: CGFloat = 16
    static let previewHeight: CGFloat = 96
    static let cornerRadius: CGFloat = 26
    /// Transparent space around the panel inside its window, where the shadow is drawn.
    static let shadowMargin: CGFloat = 44

    static var windowSize: CGSize {
        CGSize(width: width + shadowMargin * 2, height: height + shadowMargin * 2)
    }
}

enum MoveDirection: Sendable {
    case up, down, left, right
}

/// What a key press in the panel means.
enum PanelAction: Equatable, Sendable {
    case move(MoveDirection, extend: Bool)
    case copy
    case copyKeepingOpen
    case paste
    case quickLook
    case closePreview
    case remove
    case togglePin
    case selectAll
    case selectTab(PanelTab)
    case nextTab
    case previousTab
    case openPreferences
    case close
}

/// Maps key presses to panel actions. Keys that return nil go to the search field,
/// which is how "type to search" works while the grid keeps its shortcuts.
enum PanelKeyMap {
    private enum Key {
        static let returnKey: UInt16 = 36
        static let enter: UInt16 = 76
        static let tab: UInt16 = 48
        static let space: UInt16 = 49
        static let delete: UInt16 = 51
        static let forwardDelete: UInt16 = 117
        static let escape: UInt16 = 53
        static let left: UInt16 = 123
        static let right: UInt16 = 124
        static let down: UInt16 = 125
        static let up: UInt16 = 126
        static let a: UInt16 = 0
        static let c: UInt16 = 8
        static let p: UInt16 = 35
        static let w: UInt16 = 13
        static let comma: UInt16 = 43
        static let one: UInt16 = 18
        static let two: UInt16 = 19
        static let three: UInt16 = 20
    }

    /// - Parameters:
    ///   - queryIsEmpty: Space and ⌫ act on the selected item only while nothing is typed.
    ///   - previewVisible: Space and Escape close an open Quick Look preview first.
    ///   - hasTextSelection: ⌘C copies the selected item unless text is selected in the search field.
    static func action(
        keyCode: UInt16,
        modifiers: NSEvent.ModifierFlags,
        queryIsEmpty: Bool,
        previewVisible: Bool,
        hasTextSelection: Bool = false
    ) -> PanelAction? {
        let flags = modifiers.intersection([.command, .option, .control, .shift])
        let command = flags == .command
        let none = flags.isEmpty
        let shiftOnly = flags == .shift

        switch keyCode {
        case Key.escape:
            return previewVisible ? .closePreview : .close

        case Key.returnKey, Key.enter:
            if command { return .paste }
            return none ? .copy : nil

        case Key.space:
            guard none else { return nil }
            if previewVisible { return .closePreview }
            return queryIsEmpty ? .quickLook : nil

        case Key.delete, Key.forwardDelete:
            if command { return .remove }
            return none && queryIsEmpty ? .remove : nil

        case Key.up:
            return none || shiftOnly ? .move(.up, extend: shiftOnly) : nil
        case Key.down:
            return none || shiftOnly ? .move(.down, extend: shiftOnly) : nil
        case Key.left:
            return none || shiftOnly ? .move(.left, extend: shiftOnly) : nil
        case Key.right:
            return none || shiftOnly ? .move(.right, extend: shiftOnly) : nil

        case Key.tab:
            if none { return .nextTab }
            return shiftOnly ? .previousTab : nil

        case Key.p:
            return command ? .togglePin : nil
        case Key.c:
            return command && !hasTextSelection ? .copyKeepingOpen : nil
        case Key.a:
            return command && queryIsEmpty ? .selectAll : nil
        case Key.w:
            return command ? .close : nil
        case Key.comma:
            return command ? .openPreferences : nil
        case Key.one:
            return command ? .selectTab(.screenshots) : nil
        case Key.two:
            return command ? .selectTab(.clipboard) : nil
        case Key.three:
            return command ? .selectTab(.pinned) : nil

        default:
            return nil
        }
    }
}

/// Arrow-key movement through sections that are each laid out as a grid.
enum GridNavigator {
    /// Returns the flat index to move to. `sectionCounts` lists how many items each
    /// section holds, in display order.
    static func target(from index: Int?, direction: MoveDirection, sectionCounts: [Int], columns: Int) -> Int? {
        let total = sectionCounts.reduce(0, +)
        guard total > 0, columns > 0 else { return nil }
        guard let index, index >= 0, index < total else { return 0 }

        var sectionStart = 0
        var section = 0
        for (candidate, count) in sectionCounts.enumerated() {
            if index < sectionStart + count {
                section = candidate
                break
            }
            sectionStart += count
        }
        let count = sectionCounts[section]
        let local = index - sectionStart
        let column = local % columns
        let row = local / columns
        let lastRow = (count - 1) / columns

        switch direction {
        case .left:
            return max(0, index - 1)

        case .right:
            return min(total - 1, index + 1)

        case .down:
            if row < lastRow {
                return sectionStart + min(local + columns, count - 1)
            }
            var next = section + 1
            while next < sectionCounts.count, sectionCounts[next] == 0 { next += 1 }
            guard next < sectionCounts.count else { return index }
            return sectionStart + count + min(column, sectionCounts[next] - 1)

        case .up:
            if row > 0 {
                return index - columns
            }
            var previous = section - 1
            while previous >= 0, sectionCounts[previous] == 0 { previous -= 1 }
            guard previous >= 0 else { return index }
            let previousCount = sectionCounts[previous]
            let previousStart = sectionStart - previousCount
            let previousLastRow = (previousCount - 1) / columns
            return previousStart + min(previousLastRow * columns + column, previousCount - 1)
        }
    }
}

/// The selected items, with Finder-style click, ⌘-click and ⇧-click behavior.
struct SelectionState: Equatable, Sendable {
    private(set) var selected: Set<Int64> = []
    /// The item that keyboard actions start from.
    private(set) var cursor: Int64?
    /// The fixed end of a ⇧ range.
    private(set) var anchor: Int64?

    var isEmpty: Bool { selected.isEmpty }

    func contains(_ id: Int64) -> Bool { selected.contains(id) }

    mutating func clear() {
        selected = []
        cursor = nil
        anchor = nil
    }

    /// A plain click or arrow key: select exactly this item.
    mutating func selectOnly(_ id: Int64) {
        selected = [id]
        cursor = id
        anchor = id
    }

    /// A ⌘-click: add or remove this item.
    mutating func toggle(_ id: Int64) {
        if selected.contains(id) {
            selected.remove(id)
            if cursor == id { cursor = selected.first }
            if anchor == id { anchor = cursor }
        } else {
            selected.insert(id)
            cursor = id
            anchor = id
        }
    }

    /// A ⇧-click or ⇧-arrow: select everything between the anchor and this item.
    mutating func extend(to id: Int64, order: [Int64]) {
        guard let anchor, let start = order.firstIndex(of: anchor), let end = order.firstIndex(of: id) else {
            selectOnly(id)
            return
        }
        selected = Set(order[min(start, end)...max(start, end)])
        cursor = id
    }

    mutating func selectAll(order: [Int64]) {
        selected = Set(order)
        if cursor == nil { cursor = order.first }
        if anchor == nil { anchor = order.first }
    }

    /// Drops identifiers that are no longer shown.
    mutating func prune(to order: [Int64]) {
        let valid = Set(order)
        selected.formIntersection(valid)
        if let cursor, !valid.contains(cursor) { self.cursor = selected.first }
        if let anchor, !valid.contains(anchor) { self.anchor = cursor }
    }

    /// The selected identifiers in display order.
    func ordered(in order: [Int64]) -> [Int64] {
        order.filter { selected.contains($0) }
    }
}
