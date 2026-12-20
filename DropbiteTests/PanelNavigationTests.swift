import AppKit
import XCTest
@testable import Dropbite

/// Tests for keyboard control: the key map, grid movement and selection.
final class PanelNavigationTests: XCTestCase {
    // MARK: - Key map

    private func action(
        _ keyCode: UInt16, _ modifiers: NSEvent.ModifierFlags = [],
        queryIsEmpty: Bool = true, previewVisible: Bool = false, hasTextSelection: Bool = false
    ) -> PanelAction? {
        PanelKeyMap.action(
            keyCode: keyCode, modifiers: modifiers, queryIsEmpty: queryIsEmpty,
            previewVisible: previewVisible, hasTextSelection: hasTextSelection)
    }

    func testReturnCopiesAndCommandReturnPastes() {
        XCTAssertEqual(action(36), .copy)
        XCTAssertEqual(action(36, .command), .paste)
        XCTAssertEqual(action(36, queryIsEmpty: false), .copy)
    }

    func testArrowsMoveEvenWhileSearching() {
        XCTAssertEqual(action(126, queryIsEmpty: false), .move(.up, extend: false))
        XCTAssertEqual(action(125), .move(.down, extend: false))
        XCTAssertEqual(action(123), .move(.left, extend: false))
        XCTAssertEqual(action(124, .shift), .move(.right, extend: true))
        XCTAssertNil(action(123, .command), "⌘← stays a text editing key")
    }

    func testSpaceOpensQuickLookOnlyWhenNothingIsTyped() {
        XCTAssertEqual(action(49), .quickLook)
        XCTAssertNil(action(49, queryIsEmpty: false), "Space must type a space in a search")
        XCTAssertEqual(action(49, queryIsEmpty: false, previewVisible: true), .closePreview)
    }

    func testDeleteRemovesOnlyWhenNothingIsTyped() {
        XCTAssertEqual(action(51), .remove)
        XCTAssertNil(action(51, queryIsEmpty: false), "⌫ must delete a character in a search")
        XCTAssertEqual(action(51, .command, queryIsEmpty: false), .remove)
    }

    func testEscapeClosesPreviewFirstThenThePanel() {
        XCTAssertEqual(action(53, previewVisible: true), .closePreview)
        XCTAssertEqual(action(53), .close)
    }

    func testCommandShortcuts() {
        XCTAssertEqual(action(35, .command), .togglePin)
        XCTAssertNil(action(35), "A plain P is typed into the search field")
        XCTAssertEqual(action(18, .command), .selectTab(.screenshots))
        XCTAssertEqual(action(19, .command), .selectTab(.clipboard))
        XCTAssertEqual(action(20, .command), .selectTab(.pinned))
        XCTAssertEqual(action(43, .command), .openPreferences)
        XCTAssertEqual(action(48), .nextTab)
        XCTAssertEqual(action(48, .shift), .previousTab)
        XCTAssertEqual(action(8, .command), .copyKeepingOpen)
        XCTAssertNil(action(8, .command, hasTextSelection: true), "⌘C copies selected search text")
    }

    func testOrdinaryTypingIsNotIntercepted() {
        for keyCode: UInt16 in [0, 1, 2, 11, 45, 46] {
            XCTAssertNil(action(keyCode), "Key \(keyCode) should reach the search field")
        }
    }

    // MARK: - Grid movement

    private func move(_ index: Int?, _ direction: MoveDirection, _ counts: [Int], columns: Int = 4) -> Int? {
        GridNavigator.target(from: index, direction: direction, sectionCounts: counts, columns: columns)
    }

    func testMovementInsideOneSection() {
        // 10 items in 4 columns: rows are 0-3, 4-7, 8-9.
        XCTAssertEqual(move(0, .right, [10]), 1)
        XCTAssertEqual(move(1, .left, [10]), 0)
        XCTAssertEqual(move(0, .left, [10]), 0)
        XCTAssertEqual(move(9, .right, [10]), 9)
        XCTAssertEqual(move(1, .down, [10]), 5)
        XCTAssertEqual(move(5, .up, [10]), 1)
        XCTAssertEqual(move(1, .up, [10]), 1)
        XCTAssertEqual(move(7, .down, [10]), 9, "Moving down into a short last row lands on its last item")
        XCTAssertEqual(move(9, .down, [10]), 9)
    }

    func testMovementAcrossSections() {
        // Section A: 0-5 (rows 0-3, 4-5). Section B: 6-8.
        let counts = [6, 3]
        XCTAssertEqual(move(4, .down, counts), 6)
        XCTAssertEqual(move(5, .down, counts), 7)
        XCTAssertEqual(move(3, .down, counts), 5, "Short last row of the same section comes first")
        XCTAssertEqual(move(6, .up, counts), 4)
        XCTAssertEqual(move(8, .up, counts), 5, "Column 2 does not exist in the row above, so the last item is used")
        XCTAssertEqual(move(5, .right, counts), 6, "Right continues into the next section")
        XCTAssertEqual(move(6, .left, counts), 5)
    }

    func testEmptySectionsAreSkipped() {
        let counts = [2, 0, 3]
        XCTAssertEqual(move(0, .down, counts), 2)
        XCTAssertEqual(move(2, .up, counts), 0)
    }

    func testNoSelectionStartsAtFirstItemAndEmptyGridDoesNothing() {
        XCTAssertEqual(move(nil, .down, [3]), 0)
        XCTAssertEqual(move(99, .down, [3]), 0)
        XCTAssertNil(move(nil, .down, []))
        XCTAssertNil(move(0, .down, [0, 0]))
    }

    // MARK: - Selection

    private let order: [Int64] = [10, 20, 30, 40, 50]

    func testPlainClickSelectsOne() {
        var selection = SelectionState()
        selection.selectOnly(20)
        selection.selectOnly(40)
        XCTAssertEqual(selection.selected, [40])
        XCTAssertEqual(selection.cursor, 40)
    }

    func testCommandClickTogglesItems() {
        var selection = SelectionState()
        selection.selectOnly(10)
        selection.toggle(30)
        selection.toggle(50)
        XCTAssertEqual(selection.selected, [10, 30, 50])
        selection.toggle(30)
        XCTAssertEqual(selection.selected, [10, 50])
        XCTAssertEqual(selection.ordered(in: order), [10, 50])
    }

    func testShiftClickSelectsARange() {
        var selection = SelectionState()
        selection.selectOnly(20)
        selection.extend(to: 40, order: order)
        XCTAssertEqual(selection.selected, [20, 30, 40])
        XCTAssertEqual(selection.cursor, 40)

        // The anchor stays put, so the range can shrink and flip direction.
        selection.extend(to: 10, order: order)
        XCTAssertEqual(selection.selected, [10, 20])
    }

    func testShiftClickWithoutAnAnchorSelectsOne() {
        var selection = SelectionState()
        selection.extend(to: 30, order: order)
        XCTAssertEqual(selection.selected, [30])
    }

    func testPruneDropsItemsThatDisappeared() {
        var selection = SelectionState()
        selection.selectAll(order: order)
        XCTAssertEqual(selection.selected.count, 5)
        selection.prune(to: [10, 30])
        XCTAssertEqual(selection.selected, [10, 30])

        selection.selectOnly(30)
        selection.prune(to: [10])
        XCTAssertTrue(selection.isEmpty)
        XCTAssertNil(selection.cursor)
    }

    // MARK: - Hotkey

    func testDefaultHotKeyIsOptionSpace() {
        let combo = KeyCombo.default
        XCTAssertEqual(combo.keyCode, 49)
        XCTAssertEqual(combo.modifierFlags, .option)
        XCTAssertEqual(combo.displayString, "⌥Space")
        XCTAssertTrue(combo.isValid)
    }

    func testHotKeyNeedsAModifier() {
        XCTAssertFalse(KeyCombo(keyCode: 9, flags: []).isValid)
        XCTAssertFalse(KeyCombo(keyCode: 9, flags: .shift).isValid)
        XCTAssertTrue(KeyCombo(keyCode: 9, flags: [.control, .shift]).isValid)
        XCTAssertEqual(KeyCombo(keyCode: 9, flags: [.control, .shift]).displayString, "⌃⇧V")
        XCTAssertTrue(KeyCombo(keyCode: 122, flags: []).isValid, "Function keys work without a modifier")
    }

    // MARK: - Presentation

    func testTextTitleUsesFirstNonEmptyLine() {
        XCTAssertEqual(ItemPresentation.title(forText: "\n\n   First line  \nSecond"), "First line")
        XCTAssertEqual(ItemPresentation.title(forText: String(repeating: "a", count: 200), maxLength: 10), "aaaaaaaaaa…")
        XCTAssertEqual(ItemPresentation.title(forText: "   "), "")
    }
}
