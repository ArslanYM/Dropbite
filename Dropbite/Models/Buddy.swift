import CoreGraphics
import Foundation

/// The character that lives on screen and eats what you drag onto it.
enum BuddyKind: String, CaseIterable, Identifiable, Sendable {
    case dino
    case dragon
    case frog
    case shark
    case cat
    case monster

    var id: String { rawValue }

    /// The character's own name, as shown in the app.
    var name: String {
        switch self {
        case .dino: return L("Rex")
        case .dragon: return L("Ember")
        case .frog: return L("Pip")
        case .shark: return L("Finn")
        case .cat: return L("Mochi")
        case .monster: return L("Gulp")
        }
    }

    var species: String {
        switch self {
        case .dino: return L("Dinosaur")
        case .dragon: return L("Dragon")
        case .frog: return L("Frog")
        case .shark: return L("Shark")
        case .cat: return L("Cat")
        case .monster: return L("Monster")
        }
    }
}

enum BuddySize: String, CaseIterable, Sendable {
    case small
    case medium
    case large

    var title: String {
        switch self {
        case .small: return L("Small")
        case .medium: return L("Medium")
        case .large: return L("Large")
        }
    }

    /// The character's width and height on screen.
    var points: CGFloat {
        switch self {
        case .small: return 60
        case .medium: return 80
        case .large: return 108
        }
    }
}

/// Decides whether the mouse is carrying a drag, from the drag pasteboard's change count.
///
/// macOS has no "a drag started somewhere" notification. Every drag writes to the drag
/// pasteboard, though, so a change count that moves between mouse-down and a later
/// mouse-dragged event means something is being carried. Moving a window or selecting
/// text does not touch that pasteboard.
struct DragDetector: Equatable, Sendable {
    private(set) var isDragging = false
    private var baseline: Int?

    mutating func mouseDown(changeCount: Int) {
        baseline = changeCount
        isDragging = false
    }

    /// Returns true on the event where a drag is first recognized.
    mutating func mouseDragged(changeCount: Int) -> Bool {
        guard !isDragging else { return false }
        guard let baseline else {
            // The mouse-down was not seen (it happened in Dropbite itself).
            self.baseline = changeCount
            return false
        }
        guard changeCount != baseline else { return false }
        isDragging = true
        return true
    }

    /// Returns true if a drag was in progress.
    mutating func mouseUp() -> Bool {
        let wasDragging = isDragging
        isDragging = false
        baseline = nil
        return wasDragging
    }
}

/// Where the buddy's window and the panel beside it go. Screen coordinates, y up.
enum BuddyPlacement {
    /// The bottom right corner of the screen, clear of the Dock.
    static func defaultOrigin(windowSize: CGSize, visible: CGRect, inset: CGFloat = 8) -> CGPoint {
        CGPoint(x: visible.maxX - windowSize.width - inset, y: visible.minY + inset)
    }

    /// Whether a buddy at this spot should face right: it looks toward the middle of
    /// the screen it is on, where the things to eat come from.
    static func facesRight(buddy: CGRect, screens: [CGRect]) -> Bool {
        let screen = screens.max { area($0.intersection(buddy)) < area($1.intersection(buddy)) }
        guard let screen else { return false }
        return buddy.midX < screen.midX
    }

    /// Moves a window fully onto the screen it overlaps most, or the nearest one.
    static func clamped(origin: CGPoint, windowSize: CGSize, screens: [CGRect]) -> CGPoint {
        guard !screens.isEmpty else { return origin }
        let frame = CGRect(origin: origin, size: windowSize)
        let screen = screens.max { area($0.intersection(frame)) < area($1.intersection(frame)) }
        var best = screen ?? screens[0]
        if area(best.intersection(frame)) == 0 {
            let center = CGPoint(x: frame.midX, y: frame.midY)
            best = screens.min { distance(from: center, to: $0) < distance(from: center, to: $1) } ?? best
        }
        return CGPoint(
            x: min(max(origin.x, best.minX), max(best.minX, best.maxX - windowSize.width)),
            y: min(max(origin.y, best.minY), max(best.minY, best.maxY - windowSize.height)))
    }

    /// Places the panel beside the buddy, on the side with room, without covering it.
    static func panelOrigin(
        buddy: CGRect, panelSize: CGSize, visible: CGRect, gap: CGFloat = 10, margin: CGFloat = 12
    ) -> CGPoint {
        let minX = visible.minX + margin
        let maxX = visible.maxX - panelSize.width - margin
        let minY = visible.minY + margin
        let maxY = visible.maxY - panelSize.height - margin

        let leftX = buddy.minX - gap - panelSize.width
        let rightX = buddy.maxX + gap
        let prefersLeft = buddy.midX > visible.midX
        let sideX: CGFloat?
        if prefersLeft, leftX >= minX {
            sideX = leftX
        } else if !prefersLeft, rightX <= maxX {
            sideX = rightX
        } else if leftX >= minX {
            sideX = leftX
        } else if rightX <= maxX {
            sideX = rightX
        } else {
            sideX = nil
        }

        if let sideX {
            // Line up with the buddy's feet in the lower half, with its head in the upper half.
            let y = buddy.midY < visible.midY ? buddy.minY : buddy.maxY - panelSize.height
            return CGPoint(x: sideX, y: min(max(y, minY), max(minY, maxY)))
        }

        // Too narrow for a side: go above the buddy, or below it.
        let x = min(max(buddy.midX - panelSize.width / 2, minX), max(minX, maxX))
        let above = buddy.maxY + gap
        let y = above <= maxY ? above : buddy.minY - gap - panelSize.height
        return CGPoint(x: x, y: min(max(y, minY), max(minY, maxY)))
    }

    private static func area(_ rect: CGRect) -> CGFloat {
        rect.isNull ? 0 : rect.width * rect.height
    }

    private static func distance(from point: CGPoint, to rect: CGRect) -> CGFloat {
        let dx = max(rect.minX - point.x, 0, point.x - rect.maxX)
        let dy = max(rect.minY - point.y, 0, point.y - rect.maxY)
        return hypot(dx, dy)
    }
}
