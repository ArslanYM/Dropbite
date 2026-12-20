import AppKit
import SwiftUI

/// The panel's visual language: soft surfaces with thin borders, rounded type, one
/// accent taken from the buddy's color, and springy motion.
enum Theme {
    // MARK: Color

    /// The character the user picked. Set by the app when the choice changes.
    static var buddy: BuddyKind = .dino

    /// The one accent, in the buddy's color: pins, "new" markers and confirmations.
    static var accent: Color { BuddyPalette.of(buddy).body }
    /// A deeper shade of the accent, for small text and rings on light surfaces.
    static var accentDeep: Color { BuddyPalette.of(buddy).shade }
    /// Text and icons placed on the accent.
    static let onAccent = Color(red: 0.039, green: 0.039, blue: 0.039)

    /// Near-black in light mode and white in dark mode: selection rings, chips and toasts.
    /// A fixed color, so the selection stays crisp even though the panel is never the
    /// active app's main window.
    static let ink = dynamic(light: (0.09, 0.09, 0.09), dark: (1, 1, 1))
    /// Text and icons placed on `ink`.
    static let onInk = dynamic(light: (1, 1, 1), dark: (0.09, 0.09, 0.09))

    /// The page behind the cards.
    static let background = dynamic(light: (0.98, 0.98, 0.98), dark: (0.039, 0.039, 0.039))
    /// The surface of a card or the selected segment.
    static let card = dynamic(light: (1, 1, 1), dark: (0.09, 0.09, 0.09))
    /// The fill of the search field, the segmented track and text previews.
    static let field = dynamic(light: (0, 0, 0, 0.045), dark: (1, 1, 1, 0.08))
    /// A one-pixel neutral border, as on the cards.
    static let hairline = dynamic(light: (0.898, 0.898, 0.898), dark: (0.149, 0.149, 0.149))

    // MARK: Shape

    static let panelRadius: CGFloat = PanelMetrics.cornerRadius
    static let cardRadius: CGFloat = 16
    static let fieldRadius: CGFloat = 12

    // MARK: Type

    static func font(_ size: CGFloat, _ weight: Font.Weight = .regular) -> Font {
        .system(size: size, weight: weight, design: .rounded)
    }

    // MARK: Motion

    /// 1 in the app. The demo recorder lowers it to capture animations in slow motion.
    static var motionSpeed: Double = 1

    /// A playful spring with a little overshoot: selection, badges, cards popping in.
    static var pop: Animation {
        .spring(response: 0.3, dampingFraction: 0.62).speed(motionSpeed)
    }

    /// A calm spring without overshoot: layout changes and overlays.
    static var smooth: Animation {
        .spring(response: 0.36, dampingFraction: 0.86).speed(motionSpeed)
    }

    private static func dynamic(
        light: (CGFloat, CGFloat, CGFloat), dark: (CGFloat, CGFloat, CGFloat)
    ) -> Color {
        dynamic(light: (light.0, light.1, light.2, 1), dark: (dark.0, dark.1, dark.2, 1))
    }

    private static func dynamic(
        light: (CGFloat, CGFloat, CGFloat, CGFloat), dark: (CGFloat, CGFloat, CGFloat, CGFloat)
    ) -> Color {
        Color(nsColor: NSColor(name: nil) { appearance in
            let isDark = appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
            let value = isDark ? dark : light
            return NSColor(srgbRed: value.0, green: value.1, blue: value.2, alpha: value.3)
        })
    }
}
