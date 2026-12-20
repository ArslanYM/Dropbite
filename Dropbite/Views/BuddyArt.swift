import SwiftUI

/// The colors of one character.
struct BuddyPalette {
    let body: Color
    let shade: Color
    let belly: Color
    let extra: Color

    static func of(_ kind: BuddyKind) -> BuddyPalette {
        switch kind {
        case .dino:
            return BuddyPalette(
                body: rgb(0.43, 0.81, 0.53), shade: rgb(0.24, 0.62, 0.40),
                belly: rgb(0.83, 0.95, 0.78), extra: rgb(0.24, 0.62, 0.40))
        case .dragon:
            return BuddyPalette(
                body: rgb(0.97, 0.49, 0.44), shade: rgb(0.80, 0.30, 0.33),
                belly: rgb(1.0, 0.87, 0.64), extra: rgb(1.0, 0.84, 0.50))
        case .frog:
            return BuddyPalette(
                body: rgb(0.61, 0.84, 0.34), shade: rgb(0.41, 0.67, 0.24),
                belly: rgb(0.92, 0.97, 0.72), extra: rgb(0.41, 0.67, 0.24))
        case .shark:
            return BuddyPalette(
                body: rgb(0.46, 0.67, 0.93), shade: rgb(0.29, 0.49, 0.80),
                belly: rgb(0.96, 0.98, 1.0), extra: rgb(0.29, 0.49, 0.80))
        case .cat:
            return BuddyPalette(
                body: rgb(0.99, 0.73, 0.41), shade: rgb(0.89, 0.54, 0.27),
                belly: rgb(1.0, 0.94, 0.84), extra: rgb(1.0, 0.66, 0.70))
        }
    }

    private static func rgb(_ r: Double, _ g: Double, _ b: Double) -> Color {
        Color(red: r, green: g, blue: b)
    }
}

/// One character, drawn from shapes so it stays sharp at any size.
///
/// `open` runs from 0 (a closed smile) to 1 (mouth wide open, ready to be fed). The
/// view is `Animatable`, so SwiftUI redraws it for every frame of a mouth, blink or
/// gaze animation.
struct BuddyArt: View, Animatable {
    var kind: BuddyKind
    var open: CGFloat = 0
    /// 0 is eyes open, 1 is eyes shut.
    var blink: CGFloat = 0
    /// Where the eyes look, each axis from -1 to 1. Positive y looks down.
    var look: CGSize = .zero
    /// Smiling eyes, shown after a meal.
    var happy = false

    var animatableData: AnimatablePair<AnimatablePair<CGFloat, CGFloat>, AnimatablePair<CGFloat, CGFloat>> {
        get { AnimatablePair(AnimatablePair(open, blink), AnimatablePair(look.width, look.height)) }
        set {
            open = newValue.first.first
            blink = newValue.first.second
            look = CGSize(width: newValue.second.first, height: newValue.second.second)
        }
    }

    var body: some View {
        GeometryReader { proxy in
            let side = min(proxy.size.width, proxy.size.height)
            let amount = min(max(open, 0), 1.15)
            BuddyDrawing(
                kind: kind, s: side, open: amount, blink: min(max(blink, 0), 1),
                look: look, happy: happy)
                .frame(width: side, height: side)
                // The whole body stretches up a little as the mouth opens.
                .scaleEffect(x: 1 - 0.03 * amount, y: 1 + 0.07 * amount, anchor: .bottom)
                .frame(width: proxy.size.width, height: proxy.size.height)
        }
        .aspectRatio(1, contentMode: .fit)
        .accessibilityHidden(true)
    }
}

/// The layers of a character for one moment in time. All coordinates are fractions
/// of the side length, with the origin at the top left.
private struct BuddyDrawing: View {
    let kind: BuddyKind
    let s: CGFloat
    let open: CGFloat
    let blink: CGFloat
    let look: CGSize
    let happy: Bool

    private var palette: BuddyPalette { .of(kind) }
    private let ink = Color(red: 0.16, green: 0.13, blue: 0.16)
    private let mouthColor = Color(red: 0.36, green: 0.10, blue: 0.16)
    private let tongueColor = Color(red: 1.0, green: 0.52, blue: 0.58)
    private let blush = Color(red: 1.0, green: 0.62, blue: 0.66)

    // MARK: Proportions

    private var bodyTop: CGFloat {
        switch kind {
        case .frog: return 0.30
        case .shark: return 0.19
        default: return 0.21
        }
    }

    private var bodyWidth: CGFloat { kind == .frog ? 0.90 : 0.84 }
    private let bodyBottom: CGFloat = 0.94

    private var eyeY: CGFloat { kind == .frog ? 0.29 : bodyTop + 0.21 }
    private var eyeSpread: CGFloat { kind == .frog ? 0.21 : 0.17 }
    private var eyeSize: CGFloat { kind == .frog ? 0.21 : (kind == .shark ? 0.15 : 0.17) }

    private var mouthY: CGFloat { kind == .frog ? 0.53 : eyeY + 0.16 }

    private var mouthWidth: CGFloat {
        switch kind {
        case .frog: return lerp(0.36, 0.64)
        case .shark: return lerp(0.30, 0.58)
        default: return lerp(0.22, 0.52)
        }
    }

    private var mouthDepth: CGFloat { lerp(0.045, kind == .frog ? 0.30 : 0.33) }
    private var mouthTop: CGFloat { mouthY - 0.02 * open }

    private func lerp(_ from: CGFloat, _ to: CGFloat) -> CGFloat {
        from + (to - from) * open
    }

    // MARK: Body

    var body: some View {
        ZStack {
            ellipse(0.5, 0.955, 0.64, 0.07).fill(Color.black.opacity(0.14))
            behind
            bodyPath.fill(palette.body)
            bodyPath.fill(
                LinearGradient(
                    colors: [palette.shade.opacity(0), palette.shade.opacity(0), palette.shade.opacity(0.4)],
                    startPoint: .top, endPoint: .bottom))
            ellipse(0.5, mouthY + 0.17, 0.62, 0.52).fill(palette.belly).clipShape(bodyPath)
            // A soft highlight on the forehead.
            ellipse(0.36, bodyTop + 0.07, 0.24, 0.08).fill(Color.white.opacity(0.22)).clipShape(bodyPath)
            front
            cheeks
            eyes
            mouth
        }
        .frame(width: s, height: s)
    }

    private var bodyPath: Path {
        Path(
            roundedRect: rect(0.5, (bodyTop + bodyBottom) / 2, bodyWidth, bodyBottom - bodyTop),
            cornerRadius: (kind == .frog ? 0.30 : 0.35) * s, style: .continuous)
    }

    // MARK: Features behind the body

    @ViewBuilder
    private var behind: some View {
        switch kind {
        case .dino:
            ForEach([0.31, 0.5, 0.69] as [CGFloat], id: \.self) { x in
                blob(triangle((x - 0.08, bodyTop + 0.06), (x, bodyTop - (x == 0.5 ? 0.12 : 0.09)), (x + 0.08, bodyTop + 0.06)),
                     palette.extra)
            }
            blob(triangle((0.84, 0.72), (1.0, 0.66), (0.88, 0.90)), palette.shade)
        case .dragon:
            mirrored {
                blob(triangle((0.14, 0.44), (-0.05, 0.30), (0.0, 0.47), (-0.04, 0.57), (0.04, 0.58), (0.03, 0.67), (0.14, 0.66)),
                     palette.shade)
            }
            mirrored { blob(triangle((0.23, 0.28), (0.16, 0.05), (0.37, 0.22)), palette.extra) }
            blob(triangle((0.84, 0.74), (1.0, 0.70), (0.88, 0.90)), palette.shade)
        case .frog:
            EmptyView()
        case .shark:
            blob(triangle((0.38, 0.25), (0.57, 0.01), (0.66, 0.25)), palette.extra)
            mirrored { blob(triangle((0.11, 0.58), (-0.04, 0.74), (0.15, 0.76)), palette.extra) }
        case .cat:
            mirrored { blob(triangle((0.13, 0.36), (0.16, 0.05), (0.43, 0.23)), palette.body) }
            mirrored { blob(triangle((0.20, 0.28), (0.21, 0.14), (0.33, 0.23)), palette.extra) }
            blob(Path { path in
                path.move(to: pt(0.90, 0.86))
                path.addQuadCurve(to: pt(0.98, 0.56), control: pt(1.06, 0.78))
            }.strokedPath(StrokeStyle(lineWidth: 0.07 * s, lineCap: .round)), palette.shade)
        }
    }

    // MARK: Features on the body

    @ViewBuilder
    private var front: some View {
        if kind != .shark {
            mirrored { ellipse(0.33, 0.945, 0.21, 0.09).fill(palette.shade) }
        }
        switch kind {
        case .dino, .dragon:
            mirrored { ellipse(0.46, mouthY - 0.055, 0.024, 0.024).fill(ink.opacity(0.55)) }
        case .frog:
            mirrored { ellipse(0.5 - eyeSpread, eyeY, 0.31, 0.31).fill(palette.body) }
        case .shark:
            // Gills.
            mirrored {
                Path { path in
                    for offset in [0.0, 0.035] as [CGFloat] {
                        path.move(to: pt(0.13 + offset, mouthY - 0.03))
                        path.addLine(to: pt(0.13 + offset, mouthY + 0.05))
                    }
                }
                .stroke(palette.shade, style: StrokeStyle(lineWidth: 0.014 * s, lineCap: .round))
            }
        case .cat:
            Path { path in
                for (x, length) in [(0.42, 0.055), (0.5, 0.08), (0.58, 0.055)] as [(CGFloat, CGFloat)] {
                    path.move(to: pt(x, bodyTop + 0.025))
                    path.addLine(to: pt(x, bodyTop + 0.025 + length))
                }
            }
            .stroke(palette.shade, style: StrokeStyle(lineWidth: 0.026 * s, lineCap: .round))
            mirrored {
                Path { path in
                    path.move(to: pt(0.17, mouthY + 0.0))
                    path.addLine(to: pt(0.02, mouthY - 0.03))
                    path.move(to: pt(0.17, mouthY + 0.045))
                    path.addLine(to: pt(0.02, mouthY + 0.065))
                }
                .stroke(ink.opacity(0.45), style: StrokeStyle(lineWidth: 0.013 * s, lineCap: .round))
            }
            blob(triangle((0.47, mouthY - 0.07), (0.53, mouthY - 0.07), (0.5, mouthY - 0.035)), palette.extra)
        }
    }

    private var cheeks: some View {
        mirrored {
            ellipse(0.5 - (kind == .frog ? 0.36 : 0.31), mouthY + 0.005, 0.11, 0.075).fill(blush.opacity(0.85))
        }
    }

    // MARK: Eyes

    @ViewBuilder
    private var eyes: some View {
        let lift = 0.025 * open
        ForEach([-1, 1] as [CGFloat], id: \.self) { side in
            let x = 0.5 + side * eyeSpread
            let y = eyeY - lift
            if happy {
                Path { path in
                    path.move(to: pt(x - 0.065, y + 0.025))
                    path.addQuadCurve(to: pt(x + 0.065, y + 0.025), control: pt(x, y - 0.085))
                }
                .stroke(ink, style: StrokeStyle(lineWidth: 0.034 * s, lineCap: .round))
            } else {
                let size = eyeSize * (1 + 0.14 * open)
                let lid = 1 - 0.9 * blink
                ellipse(x, y, size, size * lid).fill(Color.white)
                ellipse(x + look.width * 0.03, y + look.height * 0.03 * lid, size * 0.58, size * 0.58 * lid)
                    .fill(ink)
                ellipse(x + look.width * 0.03 - size * 0.14, y + (look.height * 0.03 - size * 0.14) * lid,
                        size * 0.2, size * 0.2 * lid)
                    .fill(Color.white)
            }
        }
    }

    // MARK: Mouth

    private var mouthPath: Path {
        let half = mouthWidth / 2
        let top = mouthTop
        let depth = mouthDepth
        return Path { path in
            path.move(to: pt(0.5 - half, top))
            // Closed, the top edge sags into a smile. Open, it is straight.
            path.addQuadCurve(to: pt(0.5 + half, top), control: pt(0.5, top + depth * 0.9 * (1 - min(open * 2.5, 1))))
            path.addCurve(
                to: pt(0.5 - half, top),
                control1: pt(0.5 + half, top + depth * 1.34),
                control2: pt(0.5 - half, top + depth * 1.34))
            path.closeSubpath()
        }
    }

    private var teethCount: Int {
        switch kind {
        case .dino: return 4
        case .shark: return 6
        case .dragon, .cat: return 2
        case .frog: return 0
        }
    }

    private var teethPath: Path {
        let height = min(kind == .shark ? 0.085 : 0.07, mouthDepth * 0.42)
        let top = mouthTop - 0.004
        return Path { path in
            switch kind {
            case .dino, .shark:
                let count = teethCount
                let span = mouthWidth * 0.86
                let width = span / CGFloat(count)
                for index in 0..<count {
                    let x = 0.5 - span / 2 + width * CGFloat(index)
                    path.move(to: pt(x + width * 0.08, top))
                    path.addLine(to: pt(x + width / 2, top + height))
                    path.addLine(to: pt(x + width * 0.92, top))
                    path.closeSubpath()
                }
            case .dragon, .cat:
                let offset = mouthWidth * (kind == .dragon ? 0.30 : 0.22)
                let width = kind == .dragon ? 0.075 : 0.05
                for side in [-1, 1] as [CGFloat] {
                    let x = 0.5 + side * offset
                    path.move(to: pt(x - width / 2, top))
                    path.addLine(to: pt(x, top + height * (kind == .dragon ? 1.15 : 0.8)))
                    path.addLine(to: pt(x + width / 2, top))
                    path.closeSubpath()
                }
            case .frog:
                break
            }
        }
    }

    private var mouth: some View {
        let path = mouthPath
        let reveal = min(max((open - 0.08) * 3, 0), 1)
        return ZStack {
            path.fill(mouthColor)
            ellipse(0.5, mouthTop + mouthDepth * 1.02, mouthWidth * 0.62, mouthDepth * 0.8)
                .fill(tongueColor)
                .opacity(reveal)
                .clipShape(path)
            teethPath.fill(Color.white).opacity(reveal).clipShape(path)
            path.stroke(ink.opacity(0.85), style: StrokeStyle(lineWidth: 0.022 * s, lineCap: .round, lineJoin: .round))
        }
    }

    // MARK: Helpers

    private func pt(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
        CGPoint(x: x * s, y: y * s)
    }

    private func rect(_ cx: CGFloat, _ cy: CGFloat, _ w: CGFloat, _ h: CGFloat) -> CGRect {
        CGRect(x: (cx - w / 2) * s, y: (cy - h / 2) * s, width: w * s, height: h * s)
    }

    private func ellipse(_ cx: CGFloat, _ cy: CGFloat, _ w: CGFloat, _ h: CGFloat) -> Path {
        Path(ellipseIn: rect(cx, cy, w, h))
    }

    /// A closed polygon. Named for its most common use.
    private func triangle(_ points: (CGFloat, CGFloat)...) -> Path {
        Path { path in
            guard let first = points.first else { return }
            path.move(to: pt(first.0, first.1))
            for point in points.dropFirst() {
                path.addLine(to: pt(point.0, point.1))
            }
            path.closeSubpath()
        }
    }

    /// A filled shape with softened corners.
    private func blob(_ path: Path, _ color: Color) -> some View {
        ZStack {
            path.fill(color)
            path.stroke(color, style: StrokeStyle(lineWidth: 0.035 * s, lineCap: .round, lineJoin: .round))
        }
    }

    /// Draws content designed for the left side on both sides.
    private func mirrored<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        let view = content()
        return ZStack {
            view
            view.scaleEffect(x: -1, y: 1, anchor: .center)
        }
        .frame(width: s, height: s)
    }
}
