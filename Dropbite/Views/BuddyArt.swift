import SwiftUI

/// The colors of one character.
struct BuddyPalette {
    let body: Color
    /// The cel-shaded side of the body.
    let shade: Color
    let belly: Color
    /// A second color for horns, plates, fins or inner ears.
    let extra: Color
    /// The line around every shape: a dark tone of the body, never plain black.
    let outline: Color
    let iris: Color

    static func of(_ kind: BuddyKind) -> BuddyPalette {
        switch kind {
        case .dino:
            return BuddyPalette(
                body: rgb(0.47, 0.82, 0.50), shade: rgb(0.30, 0.67, 0.44), belly: rgb(0.99, 0.94, 0.74),
                extra: rgb(1.0, 0.62, 0.42), outline: rgb(0.12, 0.31, 0.25), iris: rgb(1.0, 0.72, 0.30))
        case .dragon:
            return BuddyPalette(
                body: rgb(0.97, 0.47, 0.38), shade: rgb(0.84, 0.31, 0.32), belly: rgb(1.0, 0.87, 0.58),
                extra: rgb(1.0, 0.93, 0.76), outline: rgb(0.40, 0.11, 0.15), iris: rgb(1.0, 0.82, 0.30))
        case .frog:
            return BuddyPalette(
                body: rgb(0.56, 0.83, 0.38), shade: rgb(0.38, 0.69, 0.30), belly: rgb(0.98, 0.97, 0.74),
                extra: rgb(0.34, 0.64, 0.28), outline: rgb(0.14, 0.34, 0.17), iris: rgb(1.0, 0.66, 0.26))
        case .shark:
            return BuddyPalette(
                body: rgb(0.44, 0.64, 0.92), shade: rgb(0.31, 0.48, 0.80), belly: rgb(0.97, 0.98, 1.0),
                extra: rgb(0.31, 0.48, 0.80), outline: rgb(0.11, 0.19, 0.42), iris: rgb(0.52, 0.86, 1.0))
        case .cat:
            return BuddyPalette(
                body: rgb(1.0, 0.77, 0.46), shade: rgb(0.94, 0.61, 0.34), belly: rgb(1.0, 0.96, 0.89),
                extra: rgb(1.0, 0.68, 0.72), outline: rgb(0.44, 0.23, 0.12), iris: rgb(0.50, 0.84, 0.50))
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
///
/// Every character is built the same way, back to front: tail and wings, torso, feet,
/// arms, whatever grows out of the head, the head, then the face. Each piece gets a
/// dark outline and a cel-shaded side, which is what makes the set read as one family.
private struct BuddyDrawing: View {
    let kind: BuddyKind
    let s: CGFloat
    let open: CGFloat
    let blink: CGFloat
    let look: CGSize
    let happy: Bool

    private var palette: BuddyPalette { .of(kind) }
    private let ink = Color(red: 0.13, green: 0.10, blue: 0.16)
    private let mouthColor = Color(red: 0.42, green: 0.10, blue: 0.18)
    private let tongueColor = Color(red: 1.0, green: 0.50, blue: 0.56)
    private let blush = Color(red: 1.0, green: 0.56, blue: 0.62)

    // MARK: Proportions

    /// The head grows a little as the mouth opens, to make room for it.
    private var headTop: CGFloat { (kind == .frog ? 0.25 : 0.14) - 0.025 * open }
    private var headBottom: CGFloat { 0.65 + 0.055 * open }
    private var headWidth: CGFloat { kind == .frog ? 0.88 : (kind == .shark ? 0.76 : 0.82) }

    private var eyeY: CGFloat { (kind == .frog ? 0.265 : 0.385) - 0.03 * open }
    private var eyeSpread: CGFloat { kind == .frog ? 0.215 : 0.17 }
    private var eyeWidth: CGFloat { kind == .shark ? 0.125 : 0.145 }

    private var mouthTop: CGFloat { (kind == .frog ? 0.485 : 0.505) - 0.035 * open }
    private var mouthWidth: CGFloat {
        switch kind {
        case .frog: return lerp(0.30, 0.62)
        case .shark: return lerp(0.24, 0.54)
        default: return lerp(0.17, 0.48)
        }
    }
    private var mouthDepth: CGFloat { lerp(0.04, 0.215) }

    private func lerp(_ from: CGFloat, _ to: CGFloat) -> CGFloat {
        from + (to - from) * open
    }

    // MARK: Body

    var body: some View {
        ZStack {
            ellipse(0.5, 0.955, 0.60, 0.065).fill(Color.black.opacity(0.16))
            tail
            wings
            torso
            feet
            arms
            crown
            head
            face
        }
        .frame(width: s, height: s)
    }

    private var headPath: Path {
        bun(0.5, headTop, headBottom, headWidth, crown: kind == .shark ? 0.42 : 0.64)
    }

    private var torsoPath: Path {
        bun(0.5, 0.56, 0.95, kind == .shark ? 0.50 : 0.54, crown: 0.7)
    }

    // MARK: Behind the body

    @ViewBuilder
    private var tail: some View {
        switch kind {
        case .dino:
            piece(curve((0.66, 0.78), (0.99, 0.60), (0.70, 0.94), bend: (0.92, 0.76), back: (0.92, 0.95)), palette.body)
            piece(polygon((0.86, 0.70), (0.93, 0.59), (0.96, 0.72)), palette.extra)
        case .dragon:
            piece(curve((0.66, 0.80), (0.95, 0.66), (0.70, 0.94), bend: (0.88, 0.80), back: (0.90, 0.95)), palette.body)
            piece(polygon((0.90, 0.70), (0.985, 0.54), (1.03, 0.74)), palette.shade)
        case .frog:
            EmptyView()
        case .shark:
            piece(polygon((0.68, 0.81), (0.93, 0.64), (0.875, 0.80), (0.95, 0.93), (0.70, 0.90)), palette.body, shaded: true)
        case .cat:
            piece(stroked(width: 0.085) { path in
                path.move(to: pt(0.70, 0.88))
                path.addCurve(to: pt(0.90, 0.52), control1: pt(0.92, 0.90), control2: pt(1.0, 0.68))
            }, palette.body)
            piece(stroked(width: 0.085) { path in
                path.move(to: pt(0.925, 0.585))
                path.addQuadCurve(to: pt(0.90, 0.52), control: pt(0.93, 0.545))
            }, palette.shade)
        }
    }

    @ViewBuilder
    private var wings: some View {
        if kind == .dragon {
            // Small bat wings: one arc out to the tip, two scallops back.
            let wing = Path { path in
                path.move(to: pt(0.32, 0.60))
                path.addQuadCurve(to: pt(0.045, 0.43), control: pt(0.13, 0.42))
                path.addQuadCurve(to: pt(0.115, 0.62), control: pt(0.125, 0.52))
                path.addQuadCurve(to: pt(0.20, 0.735), control: pt(0.185, 0.65))
                path.addLine(to: pt(0.32, 0.72))
                path.closeSubpath()
            }
            mirrored { piece(wing, Color(red: 1.0, green: 0.70, blue: 0.46)) }
        }
    }

    private var torso: some View {
        ZStack {
            piece(torsoPath, palette.body, shaded: true)
            ellipse(0.5, 0.80, kind == .shark ? 0.34 : 0.33, 0.30).fill(palette.belly).clipShape(torsoPath)
            if kind == .dino || kind == .dragon {
                // The ridges of a reptile's belly.
                Path { path in
                    for y in [0.76, 0.83] as [CGFloat] {
                        path.move(to: pt(0.385, y))
                        path.addQuadCurve(to: pt(0.615, y), control: pt(0.5, y + 0.03))
                    }
                }
                .stroke(palette.shade.opacity(0.55), style: StrokeStyle(lineWidth: 0.014 * s, lineCap: .round))
            }
        }
    }

    @ViewBuilder
    private var feet: some View {
        if kind != .shark {
            mirrored { piece(ellipse(0.355, 0.94, kind == .frog ? 0.27 : 0.21, 0.085), palette.body) }
        }
    }

    /// Short arms that go up when there is food coming.
    private var arms: some View {
        let raise = 0.08 * open
        return mirrored {
            if kind == .shark {
                piece(curve((0.30, 0.65 - raise * 0.4), (0.115, 0.775 - raise * 1.8), (0.28, 0.80 - raise * 0.4), bend: (0.17, 0.66 - raise), back: (0.20, 0.80 - raise * 0.6)), palette.body)
            } else {
                piece(
                    ellipse(0.5, 0.5, 0.115, 0.185)
                        .applying(CGAffineTransform(translationX: -0.5 * s, y: -0.5 * s)
                            .concatenating(CGAffineTransform(rotationAngle: 0.5 + 1.1 * open))
                            .concatenating(CGAffineTransform(translationX: 0.235 * s, y: (0.72 - raise) * s))),
                    palette.body)
            }
        }
    }

    // MARK: On top of the head

    @ViewBuilder
    private var crown: some View {
        let top = headTop
        switch kind {
        case .dino:
            ForEach([0.33, 0.5, 0.67] as [CGFloat], id: \.self) { x in
                let lift: CGFloat = x == 0.5 ? 0.115 : 0.075
                piece(polygon((x - 0.085, top + 0.085), (x + 0.012, top - lift), (x + 0.085, top + 0.085)), palette.extra)
            }
        case .dragon:
            mirrored {
                piece(curve((0.25, top + 0.13), (0.15, top - 0.12), (0.39, top + 0.045), bend: (0.14, top + 0.03), back: (0.27, top - 0.02)),
                      palette.extra)
            }
        case .frog:
            EmptyView()
        case .shark:
            piece(curve((0.38, top + 0.11), (0.60, top - 0.15), (0.66, top + 0.10), bend: (0.44, top - 0.04), back: (0.60, top)),
                  palette.body, shaded: true)
        case .cat:
            mirrored {
                piece(polygon((0.135, top + 0.24), (0.155, top - 0.10), (0.44, top + 0.085)), palette.body)
                polygon((0.195, top + 0.16), (0.20, top - 0.005), (0.35, top + 0.085)).fill(palette.extra)
            }
        }
    }

    // MARK: Head

    private var head: some View {
        let path = headPath
        return ZStack {
            if kind == .frog {
                // The eye domes are part of the head's outline.
                pieces([path, ellipse(0.5 - eyeSpread, eyeY, 0.30, 0.30), ellipse(0.5 + eyeSpread, eyeY, 0.30, 0.30)],
                       palette.body)
                path.fill(palette.shade)
                path.offsetBy(dx: -0.03 * s, dy: -0.04 * s).fill(palette.body).clipShape(path)
            } else {
                piece(path, palette.body, shaded: true)
            }
            markings.clipShape(path)
            // A soft highlight on the forehead.
            ellipse(kind == .frog ? 0.5 : 0.36, headTop + (kind == .frog ? 0.05 : 0.085), kind == .frog ? 0.14 : 0.20, kind == .frog ? 0.045 : 0.07)
                .fill(Color.white.opacity(0.28))
                .clipShape(path)
        }
    }

    /// Lighter muzzles, spots and stripes, clipped to the head.
    @ViewBuilder
    private var markings: some View {
        switch kind {
        case .dino:
            ellipse(0.5, mouthTop + 0.07, 0.50, 0.30 + 0.16 * open).fill(Color(red: 0.66, green: 0.91, blue: 0.62))
        case .dragon:
            ellipse(0.5, mouthTop + 0.07, 0.50, 0.30 + 0.16 * open).fill(Color(red: 1.0, green: 0.64, blue: 0.50))
        case .frog:
            ellipse(0.5, headBottom - 0.02, 0.86, 0.34 + 0.2 * open).fill(palette.belly)
            mirrored {
                ellipse(0.40, 0.35, 0.05, 0.04).fill(palette.extra.opacity(0.7))
                ellipse(0.455, 0.40, 0.03, 0.025).fill(palette.extra.opacity(0.7))
            }
        case .shark:
            ellipse(0.5, headBottom + 0.02, 0.92, 0.50 + 0.2 * open).fill(palette.belly)
        case .cat:
            ellipse(0.5, mouthTop + 0.06, 0.44, 0.24 + 0.2 * open).fill(palette.belly)
            Path { path in
                for (x, length) in [(0.41, 0.07), (0.5, 0.10), (0.59, 0.07)] as [(CGFloat, CGFloat)] {
                    path.move(to: pt(x, headTop - 0.01))
                    path.addLine(to: pt(x, headTop + 0.03 + length))
                }
            }
            .stroke(palette.shade, style: StrokeStyle(lineWidth: 0.036 * s, lineCap: .round))
        }
    }

    // MARK: Face

    private var face: some View {
        ZStack {
            details
            mirrored {
                ellipse(0.5 - (kind == .frog ? 0.345 : 0.30), mouthTop + 0.0, 0.105, 0.065).fill(blush.opacity(0.8))
            }
            eyes
            mouth
        }
    }

    /// Nostrils, gills, noses and whiskers.
    @ViewBuilder
    private var details: some View {
        switch kind {
        case .dino, .dragon:
            mirrored { ellipse(0.458, mouthTop - 0.045, 0.022, 0.026).fill(palette.outline.opacity(0.75)) }
        case .frog:
            mirrored { ellipse(0.475, mouthTop - 0.05, 0.016, 0.016).fill(palette.outline.opacity(0.6)) }
        case .shark:
            mirrored {
                Path { path in
                    for offset in [0.0, 0.033, 0.066] as [CGFloat] {
                        path.move(to: pt(0.155 + offset, mouthTop - 0.06))
                        path.addQuadCurve(to: pt(0.165 + offset, mouthTop + 0.03), control: pt(0.14 + offset, mouthTop - 0.015))
                    }
                }
                .stroke(palette.shade, style: StrokeStyle(lineWidth: 0.014 * s, lineCap: .round))
            }
        case .cat:
            mirrored {
                Path { path in
                    path.move(to: pt(0.17, mouthTop + 0.0))
                    path.addLine(to: pt(0.02, mouthTop - 0.035))
                    path.move(to: pt(0.17, mouthTop + 0.045))
                    path.addLine(to: pt(0.02, mouthTop + 0.07))
                }
                .stroke(palette.outline.opacity(0.55), style: StrokeStyle(lineWidth: 0.013 * s, lineCap: .round))
            }
            piece(polygon((0.468, mouthTop - 0.06), (0.532, mouthTop - 0.06), (0.5, mouthTop - 0.025)), palette.extra, line: 0.03)
        }
    }

    @ViewBuilder
    private var eyes: some View {
        ForEach([-1, 1] as [CGFloat], id: \.self) { side in
            let x = 0.5 + side * eyeSpread + look.width * 0.012
            let y = eyeY + look.height * 0.012
            if happy {
                Path { path in
                    path.move(to: pt(x - 0.07, y + 0.03))
                    path.addQuadCurve(to: pt(x + 0.07, y + 0.03), control: pt(x, y - 0.095))
                }
                .stroke(ink, style: StrokeStyle(lineWidth: 0.036 * s, lineCap: .round))
            } else {
                let width = eyeWidth * (1 + 0.1 * open)
                let height = width * 1.32 * (1 - 0.92 * blink)
                let eye = ellipse(x, y, width, height)
                ZStack {
                    eye.fill(ink)
                    // The iris shows as a colored crescent in the lower half.
                    ellipse(x + look.width * 0.012, y + height * 0.2 + look.height * 0.012, width * 0.82, height * 0.72)
                        .fill(palette.iris)
                        .clipShape(eye)
                    ellipse(x + look.width * 0.018, y + height * 0.04 + look.height * 0.018, width * 0.5, height * 0.5)
                        .fill(ink)
                        .clipShape(eye)
                    ellipse(x - width * 0.2 + look.width * 0.01, y - height * 0.22, width * 0.4, height * 0.3)
                        .fill(Color.white)
                        .clipShape(eye)
                    ellipse(x + width * 0.22, y + height * 0.26, width * 0.17, height * 0.13)
                        .fill(Color.white.opacity(0.9))
                        .clipShape(eye)
                }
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

    private var teethPath: Path {
        let height = min(kind == .shark ? 0.075 : 0.06, mouthDepth * 0.4)
        let top = mouthTop - 0.004
        let bottom = mouthTop + mouthDepth
        return Path { path in
            switch kind {
            case .dino, .shark:
                let count = kind == .shark ? 6 : 4
                let span = mouthWidth * 0.84
                let width = span / CGFloat(count)
                for index in 0..<count {
                    let x = 0.5 - span / 2 + width * CGFloat(index)
                    path.move(to: pt(x + width * 0.06, top))
                    path.addLine(to: pt(x + width / 2, top + height))
                    path.addLine(to: pt(x + width * 0.94, top))
                    path.closeSubpath()
                }
                if kind == .shark {
                    // A second row from below.
                    for index in 0..<4 {
                        let x = 0.5 - span * 0.3 + span * 0.15 * CGFloat(index)
                        path.move(to: pt(x, bottom + 0.01))
                        path.addLine(to: pt(x + span * 0.075, bottom - height * 0.8))
                        path.addLine(to: pt(x + span * 0.15, bottom + 0.01))
                        path.closeSubpath()
                    }
                }
            case .dragon, .cat:
                let offset = mouthWidth * (kind == .dragon ? 0.30 : 0.24)
                let width: CGFloat = kind == .dragon ? 0.07 : 0.05
                for side in [-1, 1] as [CGFloat] {
                    let x = 0.5 + side * offset
                    path.move(to: pt(x - width / 2, top))
                    path.addLine(to: pt(x, top + height * (kind == .dragon ? 1.2 : 0.85)))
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
            ellipse(0.5, mouthTop + mouthDepth * 1.04, mouthWidth * 0.64, mouthDepth * 0.82)
                .fill(tongueColor)
                .opacity(reveal)
                .clipShape(path)
            teethPath.fill(Color.white).opacity(reveal).clipShape(path)
            path.stroke(palette.outline, style: StrokeStyle(lineWidth: 0.026 * s, lineCap: .round, lineJoin: .round))
        }
    }

    // MARK: Helpers

    private func pt(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
        CGPoint(x: x * s, y: y * s)
    }

    private func ellipse(_ cx: CGFloat, _ cy: CGFloat, _ w: CGFloat, _ h: CGFloat) -> Path {
        Path(ellipseIn: CGRect(x: (cx - w / 2) * s, y: (cy - h / 2) * s, width: w * s, height: h * s))
    }

    /// A rounded shape that is fuller at the bottom, like a bun: heads and torsos.
    private func bun(_ cx: CGFloat, _ top: CGFloat, _ bottom: CGFloat, _ width: CGFloat, crown: CGFloat) -> Path {
        let h = bottom - top
        let half = width / 2
        let mid = top + h * 0.58
        return Path { path in
            path.move(to: pt(cx, top))
            path.addCurve(to: pt(cx + half, mid), control1: pt(cx + half * crown, top), control2: pt(cx + half, top + h * 0.2))
            path.addCurve(to: pt(cx, bottom), control1: pt(cx + half, top + h * 0.92), control2: pt(cx + half * 0.6, bottom))
            path.addCurve(to: pt(cx - half, mid), control1: pt(cx - half * 0.6, bottom), control2: pt(cx - half, top + h * 0.92))
            path.addCurve(to: pt(cx, top), control1: pt(cx - half, top + h * 0.2), control2: pt(cx - half * crown, top))
            path.closeSubpath()
        }
    }

    private func polygon(_ points: (CGFloat, CGFloat)...) -> Path {
        Path { path in
            guard let first = points.first else { return }
            path.move(to: pt(first.0, first.1))
            for point in points.dropFirst() {
                path.addLine(to: pt(point.0, point.1))
            }
            path.closeSubpath()
        }
    }

    /// A horn or tail: from `start` out to `tip` along one curve, and back to `end` along another.
    private func curve(
        _ start: (CGFloat, CGFloat), _ tip: (CGFloat, CGFloat), _ end: (CGFloat, CGFloat),
        bend: (CGFloat, CGFloat), back: (CGFloat, CGFloat)
    ) -> Path {
        Path { path in
            path.move(to: pt(start.0, start.1))
            path.addQuadCurve(to: pt(tip.0, tip.1), control: pt(bend.0, bend.1))
            path.addQuadCurve(to: pt(end.0, end.1), control: pt(back.0, back.1))
            path.closeSubpath()
        }
    }

    private func stroked(width: CGFloat, _ build: (inout Path) -> Void) -> Path {
        var path = Path()
        build(&path)
        return path.strokedPath(StrokeStyle(lineWidth: width * s, lineCap: .round, lineJoin: .round))
    }

    /// One outlined shape. With `shaded`, the lower right side is a tone darker.
    private func piece(_ path: Path, _ color: Color, shaded: Bool = false, line: CGFloat = 0.052) -> some View {
        ZStack {
            path.stroke(palette.outline, style: StrokeStyle(lineWidth: line * s, lineCap: .round, lineJoin: .round))
            if shaded {
                path.fill(palette.shade)
                path.offsetBy(dx: -0.03 * s, dy: -0.04 * s).fill(color).clipShape(path)
            } else {
                path.fill(color)
            }
        }
    }

    /// Several shapes that share one outline, as if they were one shape.
    private func pieces(_ paths: [Path], _ color: Color) -> some View {
        ZStack {
            ForEach(paths.indices, id: \.self) { index in
                paths[index].stroke(palette.outline, style: StrokeStyle(lineWidth: 0.052 * s, lineJoin: .round))
            }
            ForEach(paths.indices, id: \.self) { index in
                paths[index].fill(color)
            }
        }
    }

    /// Draws content designed for the left side on both sides.
    private func mirrored<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        let view = ZStack { content() }
        return ZStack {
            view
            view.scaleEffect(x: -1, y: 1, anchor: .center)
        }
        .frame(width: s, height: s)
    }
}
