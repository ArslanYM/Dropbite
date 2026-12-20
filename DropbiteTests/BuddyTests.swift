import XCTest
@testable import Dropbite

final class DragDetectorTests: XCTestCase {
    func testADragIsRecognizedWhenTheDragPasteboardChanges() {
        var detector = DragDetector()
        detector.mouseDown(changeCount: 10)
        XCTAssertFalse(detector.mouseDragged(changeCount: 10), "moving a window writes nothing")
        XCTAssertTrue(detector.mouseDragged(changeCount: 11))
        XCTAssertTrue(detector.isDragging)
    }

    func testTheStartIsReportedOnlyOnce() {
        var detector = DragDetector()
        detector.mouseDown(changeCount: 3)
        XCTAssertTrue(detector.mouseDragged(changeCount: 4))
        XCTAssertFalse(detector.mouseDragged(changeCount: 4))
        XCTAssertFalse(detector.mouseDragged(changeCount: 5))
    }

    func testMouseUpEndsTheDragAndReportsIt() {
        var detector = DragDetector()
        detector.mouseDown(changeCount: 3)
        _ = detector.mouseDragged(changeCount: 4)
        XCTAssertTrue(detector.mouseUp())
        XCTAssertFalse(detector.isDragging)
        XCTAssertFalse(detector.mouseUp(), "nothing was being dragged any more")
    }

    func testSelectingTextIsNotADrag() {
        var detector = DragDetector()
        detector.mouseDown(changeCount: 7)
        for _ in 0..<20 {
            XCTAssertFalse(detector.mouseDragged(changeCount: 7))
        }
        XCTAssertFalse(detector.mouseUp())
    }

    func testAnOldDragDoesNotCountForTheNextPress() {
        var detector = DragDetector()
        detector.mouseDown(changeCount: 1)
        _ = detector.mouseDragged(changeCount: 2)
        _ = detector.mouseUp()
        detector.mouseDown(changeCount: 2)
        XCTAssertFalse(detector.mouseDragged(changeCount: 2))
    }

    func testAMissedMouseDownTakesTheFirstDragEventAsItsBaseline() {
        var detector = DragDetector()
        XCTAssertFalse(detector.mouseDragged(changeCount: 5))
        XCTAssertFalse(detector.mouseDragged(changeCount: 5))
        XCTAssertTrue(detector.mouseDragged(changeCount: 6))
    }
}

final class BuddyPlacementTests: XCTestCase {
    func testBuddyFacesTheMiddleOfItsScreen() {
        let screens = [CGRect(x: 0, y: 0, width: 1_440, height: 900), CGRect(x: 1_440, y: 0, width: 1_920, height: 1_080)]
        XCTAssertFalse(BuddyPlacement.facesRight(buddy: CGRect(x: 1_300, y: 8, width: 140, height: 140), screens: screens))
        XCTAssertTrue(BuddyPlacement.facesRight(buddy: CGRect(x: 8, y: 8, width: 140, height: 140), screens: screens))
        // On the second screen, the left edge is still left of that screen's middle.
        XCTAssertTrue(BuddyPlacement.facesRight(buddy: CGRect(x: 1_460, y: 8, width: 140, height: 140), screens: screens))
        XCTAssertFalse(BuddyPlacement.facesRight(buddy: CGRect(x: 3_200, y: 8, width: 140, height: 140), screens: screens))
        XCTAssertFalse(BuddyPlacement.facesRight(buddy: .zero, screens: []))
    }

    private let screen = CGRect(x: 0, y: 0, width: 1_440, height: 900)
    private let panel = CGSize(width: 780, height: 600)

    func testTheDefaultSpotIsTheBottomRightCorner() {
        let origin = BuddyPlacement.defaultOrigin(windowSize: CGSize(width: 140, height: 140), visible: screen)
        XCTAssertEqual(origin, CGPoint(x: 1_292, y: 8))
    }

    func testAWindowLeftOffScreenIsBroughtBack() {
        let size = CGSize(width: 140, height: 140)
        let origin = BuddyPlacement.clamped(origin: CGPoint(x: 1_400, y: -60), windowSize: size, screens: [screen])
        XCTAssertEqual(origin, CGPoint(x: 1_300, y: 0))
    }

    func testAWindowOnADisconnectedDisplayMovesToTheNearestScreen() {
        let size = CGSize(width: 140, height: 140)
        let origin = BuddyPlacement.clamped(origin: CGPoint(x: 3_000, y: 400), windowSize: size, screens: [screen])
        XCTAssertEqual(origin, CGPoint(x: 1_300, y: 400))
    }

    func testAWindowStaysOnTheSecondDisplay() {
        let second = CGRect(x: 1_440, y: 0, width: 1_920, height: 1_080)
        let size = CGSize(width: 140, height: 140)
        let origin = BuddyPlacement.clamped(
            origin: CGPoint(x: 2_000, y: 500), windowSize: size, screens: [screen, second])
        XCTAssertEqual(origin, CGPoint(x: 2_000, y: 500))
    }

    func testThePanelOpensToTheLeftOfABuddyOnTheRight() {
        let buddy = CGRect(x: 1_330, y: 30, width: 80, height: 80)
        let origin = BuddyPlacement.panelOrigin(buddy: buddy, panelSize: panel, visible: screen)
        XCTAssertEqual(origin.x, 1_330 - 10 - 780)
        XCTAssertEqual(origin.y, 30, "lined up with the buddy's feet")
        XCTAssertFalse(CGRect(origin: origin, size: panel).intersects(buddy))
    }

    func testThePanelOpensToTheRightOfABuddyOnTheLeft() {
        let buddy = CGRect(x: 30, y: 780, width: 80, height: 80)
        let origin = BuddyPlacement.panelOrigin(buddy: buddy, panelSize: panel, visible: screen)
        XCTAssertEqual(origin.x, 120)
        XCTAssertEqual(origin.y, 860 - 600, "lined up with the buddy's head")
    }

    func testThePanelStaysOnScreen() {
        let buddy = CGRect(x: 1_330, y: 0, width: 80, height: 80)
        let origin = BuddyPlacement.panelOrigin(buddy: buddy, panelSize: panel, visible: screen)
        XCTAssertGreaterThanOrEqual(origin.y, 12)
        XCTAssertGreaterThanOrEqual(origin.x, 12)
    }

    func testOnANarrowScreenThePanelGoesAboveOrBelowTheBuddy() {
        let narrow = CGRect(x: 0, y: 0, width: 900, height: 1_400)
        let low = CGRect(x: 410, y: 20, width: 80, height: 80)
        let above = BuddyPlacement.panelOrigin(buddy: low, panelSize: panel, visible: narrow)
        XCTAssertEqual(above.y, 110)
        XCTAssertFalse(CGRect(origin: above, size: panel).intersects(low))

        let high = CGRect(x: 410, y: 1_300, width: 80, height: 80)
        let below = BuddyPlacement.panelOrigin(buddy: high, panelSize: panel, visible: narrow)
        XCTAssertEqual(below.y, 1_300 - 10 - 600)
    }
}

@MainActor
final class BuddySettingsTests: XCTestCase {
    func testDefaultsAndPersistence() throws {
        let name = "dropbite-buddy-tests-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: name))
        defer { UserDefaults().removePersistentDomain(forName: name) }

        let settings = AppSettings(defaults: defaults)
        XCTAssertTrue(settings.buddyEnabled)
        XCTAssertEqual(settings.buddyKind, .dino)
        XCTAssertEqual(settings.buddySize, .medium)
        XCTAssertEqual(settings.panelPosition, .buddy)
        XCTAssertNil(settings.buddyOrigin)

        settings.buddyKind = .frog
        settings.buddySize = .large
        settings.buddyEnabled = false
        settings.buddyOrigin = NSPoint(x: 120, y: 48)

        let reloaded = AppSettings(defaults: defaults)
        XCTAssertEqual(reloaded.buddyKind, .frog)
        XCTAssertEqual(reloaded.buddySize, .large)
        XCTAssertFalse(reloaded.buddyEnabled)
        XCTAssertEqual(reloaded.buddyOrigin, NSPoint(x: 120, y: 48))
    }

    func testEveryCharacterHasANameAndASpecies() {
        XCTAssertEqual(BuddyKind.allCases.count, 6)
        XCTAssertEqual(Set(BuddyKind.allCases.map(\.name)).count, 6)
        for kind in BuddyKind.allCases {
            XCTAssertFalse(kind.species.isEmpty)
        }
    }
}

final class KindGrouperTests: XCTestCase {
    private var nextID: Int64 = 0

    private func item(_ kind: ItemKind, _ text: String? = nil, age: TimeInterval) -> DropbiteItem {
        nextID += 1
        return DropbiteItem(
            id: nextID, source: .drop, kind: kind, title: text ?? "item", text: text, filePaths: [],
            blobHash: nil, blobExt: nil, contentHash: "hash-\(nextID)", ocrText: nil, sourceApp: nil,
            byteSize: 0, isPinned: true, isMissing: false, isViewed: true,
            createdAt: Date(timeIntervalSince1970: 1_000_000 - age))
    }

    func testPinnedItemsAreSortedIntoGroupsInAFixedOrder() {
        let items = [
            item(.text, "remember the milk", age: 1),
            item(.file, age: 2),
            item(.link, "https://example.com/a", age: 3),
            item(.screenshot, age: 4),
            item(.image, age: 5),
            item(.recording, age: 6),
        ]
        let sections = KindGrouper.sections(for: items)
        XCTAssertEqual(sections.map(\.title), ["Links", "Files", "Images", "Notes", "Screenshots"])
        XCTAssertEqual(sections.last?.items.count, 2, "recordings sit with screenshots")
    }

    func testEmptyGroupsAreLeftOut() {
        let sections = KindGrouper.sections(for: [item(.file, age: 1), item(.file, age: 2)])
        XCTAssertEqual(sections.map(\.title), ["Files"])
        XCTAssertTrue(KindGrouper.sections(for: []).isEmpty)
    }

    func testLinksToTheSameSiteStayTogether() {
        let items = [
            item(.link, "https://github.com/one", age: 1),
            item(.link, "https://www.apple.com/mac", age: 2),
            item(.link, "https://github.com/two", age: 3),
            item(.link, "https://apple.com/iphone", age: 4),
        ]
        let links = KindGrouper.sections(for: items)[0].items.compactMap(\.text)
        XCTAssertEqual(links, [
            "https://github.com/one", "https://github.com/two",
            "https://www.apple.com/mac", "https://apple.com/iphone",
        ])
    }

    func testTheSiteIgnoresWWW() {
        XCTAssertEqual(KindGrouper.site(of: item(.link, "https://www.Example.com/x?y=1", age: 0)), "example.com")
        XCTAssertEqual(KindGrouper.site(of: item(.link, "mailto:someone@example.com", age: 0)), "")
    }

    func testASiteAlwaysGetsTheSameColor() {
        XCTAssertEqual(SiteBadge.hue(for: "github.com"), SiteBadge.hue(for: "github.com"))
        XCTAssertNotEqual(SiteBadge.hue(for: "github.com"), SiteBadge.hue(for: "apple.com"))
    }

    func testAListOfAddressesIsReadAsSeparateLinks() {
        XCTAssertEqual(
            ClipboardParser.urls(in: "https://a.example/1\nhttps://b.example/2  https://c.example/3\n") ?? [],
            ["https://a.example/1", "https://b.example/2", "https://c.example/3"])
        XCTAssertEqual(ClipboardParser.urls(in: " https://a.example ") ?? [], ["https://a.example"])
        XCTAssertNil(ClipboardParser.urls(in: "see https://a.example"))
        XCTAssertNil(ClipboardParser.urls(in: "   "))
    }
}
