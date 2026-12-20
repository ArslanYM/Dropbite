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
        case .monster:
            return BuddyPalette(
                body: rgb(0.64, 0.52, 0.95), shade: rgb(0.49, 0.37, 0.82), belly: rgb(0.86, 0.80, 1.0),
                extra: rgb(1.0, 0.93, 0.76), outline: rgb(0.22, 0.14, 0.42), iris: rgb(0.40, 0.90, 0.74))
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
    /// The characters are drawn facing left. This turns them around.
    var facesRight = false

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
                look: CGSize(width: facesRight ? -look.width : look.width, height: look.height), happy: happy)
                .frame(width: side, height: side)
                .scaleEffect(x: facesRight ? -1 : 1, y: 1)
                // The whole body stretches up a little as the mouth opens.
                .scaleEffect(x: 1 - 0.02 * amount, y: 1 + 0.04 * amount, anchor: .bottom)
                .frame(width: proxy.size.width, height: proxy.size.height)
        }
        .aspectRatio(1, contentMode: .fit)
        .accessibilityHidden(true)
    }
}

/// Where a character's jaws are and how far they open. Coordinates are fractions of
/// the side length, origin at the top left. Every character faces left.
private struct BuddyRig {
    /// The point both jaws turn around.
    var hinge: (CGFloat, CGFloat)
    /// The outline of the skull and upper jaw, as points a smooth curve runs through.
    var upper: [(CGFloat, CGFloat)]
    var lower: [(CGFloat, CGFloat)]
    /// Degrees each jaw turns when the mouth is fully open.
    var lift: CGFloat
    var drop: CGFloat
    /// The height of the line where the jaws meet, and how far forward the mouth is dark.
    var mouthY: CGFloat
    var reach: CGFloat
    var eye: (CGFloat, CGFloat)
    var eyeSize: CGFloat
    /// Teeth as (first x, last x, count, height). A count of 0 means none.
    var upperTeeth: (CGFloat, CGFloat, Int, CGFloat) = (0, 0, 0, 0)
    var lowerTeeth: (CGFloat, CGFloat, Int, CGFloat) = (0, 0, 0, 0)
    /// The tongue's center x and width.
    var tongue: (CGFloat, CGFloat)

    static func of(_ kind: BuddyKind) -> BuddyRig {
        switch kind {
        case .dino:
            return BuddyRig(
                hinge: (0.61, 0.43),
                upper: [(0.71, 0.37), (0.67, 0.23), (0.53, 0.15), (0.35, 0.17), (0.16, 0.25), (0.06, 0.35), (0.08, 0.44),
                        (0.30, 0.46), (0.50, 0.46), (0.65, 0.465)],
                lower: [(0.65, 0.44), (0.46, 0.445), (0.28, 0.45), (0.12, 0.455), (0.10, 0.50), (0.20, 0.56), (0.40, 0.60),
                        (0.58, 0.58), (0.69, 0.52)],
                lift: 15, drop: 24, mouthY: 0.455, reach: 0.17, eye: (0.44, 0.29), eyeSize: 0.125,
                upperTeeth: (0.12, 0.46, 5, 0.05), lowerTeeth: (0.16, 0.44, 4, 0.04), tongue: (0.33, 0.28))
        case .dragon:
            return BuddyRig(
                hinge: (0.59, 0.41),
                upper: [(0.69, 0.36), (0.65, 0.24), (0.53, 0.18), (0.37, 0.22), (0.21, 0.30), (0.10, 0.355), (0.10, 0.425),
                        (0.30, 0.445), (0.48, 0.445), (0.63, 0.45)],
                lower: [(0.63, 0.43), (0.45, 0.43), (0.29, 0.435), (0.15, 0.44), (0.14, 0.48), (0.25, 0.53), (0.42, 0.56),
                        (0.58, 0.55), (0.67, 0.50)],
                lift: 14, drop: 24, mouthY: 0.44, reach: 0.20, eye: (0.43, 0.31), eyeSize: 0.12,
                upperTeeth: (0.14, 0.30, 2, 0.055), tongue: (0.34, 0.24))
        case .frog:
            return BuddyRig(
                hinge: (0.64, 0.52),
                upper: [(0.74, 0.47), (0.66, 0.36), (0.50, 0.33), (0.30, 0.36), (0.13, 0.43), (0.07, 0.50),
                        (0.28, 0.535), (0.50, 0.535), (0.69, 0.54)],
                lower: [(0.69, 0.52), (0.47, 0.525), (0.26, 0.525), (0.09, 0.515), (0.09, 0.56), (0.21, 0.63), (0.42, 0.66),
                        (0.61, 0.64), (0.73, 0.58)],
                lift: 20, drop: 20, mouthY: 0.53, reach: 0.16, eye: (0.46, 0.285), eyeSize: 0.125, tongue: (0.36, 0.30))
        case .shark:
            return BuddyRig(
                hinge: (0.58, 0.60),
                upper: [(0.68, 0.40), (0.55, 0.31), (0.39, 0.31), (0.21, 0.38), (0.07, 0.49), (0.11, 0.58),
                        (0.27, 0.615), (0.45, 0.62), (0.64, 0.63)],
                lower: [(0.65, 0.60), (0.47, 0.605), (0.31, 0.60), (0.22, 0.605), (0.22, 0.65), (0.32, 0.72), (0.48, 0.77),
                        (0.63, 0.76), (0.71, 0.68)],
                lift: 13, drop: 26, mouthY: 0.61, reach: 0.27, eye: (0.37, 0.44), eyeSize: 0.10,
                upperTeeth: (0.19, 0.50, 6, 0.05), lowerTeeth: (0.25, 0.49, 5, 0.045), tongue: (0.40, 0.20))
        case .cat:
            return BuddyRig(
                hinge: (0.61, 0.45),
                upper: [(0.71, 0.37), (0.65, 0.23), (0.51, 0.17), (0.35, 0.19), (0.23, 0.28), (0.17, 0.38), (0.20, 0.455),
                        (0.36, 0.475), (0.52, 0.475), (0.65, 0.48)],
                lower: [(0.65, 0.455), (0.49, 0.46), (0.35, 0.46), (0.24, 0.455), (0.245, 0.495), (0.32, 0.54), (0.45, 0.565),
                        (0.58, 0.555), (0.68, 0.52)],
                lift: 16, drop: 22, mouthY: 0.468, reach: 0.27, eye: (0.385, 0.31), eyeSize: 0.125,
                upperTeeth: (0.24, 0.36, 2, 0.045), tongue: (0.38, 0.20))
        case .monster:
            return BuddyRig(
                hinge: (0.74, 0.56),
                upper: [(0.84, 0.50), (0.77, 0.31), (0.60, 0.20), (0.40, 0.20), (0.22, 0.29), (0.11, 0.44), (0.12, 0.555),
                        (0.34, 0.58), (0.56, 0.58), (0.78, 0.585)],
                lower: [(0.80, 0.555), (0.56, 0.565), (0.33, 0.565), (0.13, 0.555), (0.13, 0.68), (0.23, 0.82), (0.43, 0.905),
                        (0.63, 0.89), (0.78, 0.78), (0.85, 0.65)],
                lift: 30, drop: 0, mouthY: 0.57, reach: 0.20, eye: (0.35, 0.385), eyeSize: 0.165,
                upperTeeth: (0.20, 0.40, 2, 0.06), lowerTeeth: (0.42, 0.52, 1, 0.07), tongue: (0.44, 0.34))
        }
    }
}

/// The layers of a character for one moment in time.
///
/// Each character is seen from the side and has its own body, but they share one
/// skeleton: an upper and a lower jaw that turn around a hinge. Opening the mouth turns
/// the jaws apart, which is why a wide-open mouth looks like a bite and not a hole.
/// Every piece gets a dark outline and a shaded side, so the set reads as one family.
private struct BuddyDrawing: View {
    let kind: BuddyKind
    let s: CGFloat
    let open: CGFloat
    let blink: CGFloat
    let look: CGSize
    let happy: Bool

    private var palette: BuddyPalette { .of(kind) }
    private var rig: BuddyRig { .of(kind) }
    private let ink = Color(red: 0.13, green: 0.10, blue: 0.16)
    private let mouthColor = Color(red: 0.42, green: 0.10, blue: 0.18)
    private let tongueColor = Color(red: 1.0, green: 0.50, blue: 0.56)
    private let blush = Color(red: 1.0, green: 0.56, blue: 0.62)

    /// How visible the teeth and tongue are.
    private var reveal: CGFloat { min(max((open - 0.05) * 4, 0), 1) }

    var body: some View {
        let rig = rig
        let anchor = UnitPoint(x: rig.hinge.0, y: rig.hinge.1)
        return ZStack {
            ellipse(0.52, 0.955, 0.62, 0.065).fill(Color.black.opacity(0.16))
            ZStack {
                behind
                bodyParts
                throat
                layer {
                    lowerInside
                    piece(smooth(rig.lower), kind == .monster ? palette.body : palette.belly, shaded: kind == .monster)
                    lowerMarkings
                }
                .rotationEffect(.degrees(-Double(rig.drop * open)), anchor: anchor)
                layer {
                    headBack
                    teeth(rig.upperTeeth, down: true).opacity(kind == .dino || kind == .monster ? 1 : reveal)
                    headPiece
                    headFront
                    eye
                }
                .rotationEffect(.degrees(Double(rig.lift * open)), anchor: anchor)
                front
            }
            // The shark swims a little above the ground.
            .offset(y: kind == .shark ? 0.06 * s : 0)
        }
        .frame(width: s, height: s)
    }

    // MARK: Mouth

    /// The dark inside of the mouth, between the two jaws.
    private var throat: some View {
        let rig = rig
        let top = turned((rig.reach, rig.mouthY - 0.004), by: rig.lift * open)
        let bottom = turned((rig.reach, rig.mouthY + 0.004), by: -rig.drop * open)
        let hinge = CGPoint(x: rig.hinge.0, y: rig.hinge.1)
        let middle = CGPoint(x: (top.x + bottom.x) / 2, y: (top.y + bottom.y) / 2)
        // The front edge curves in toward the hinge, like the back of a mouth.
        let control = CGPoint(x: middle.x + (hinge.x - middle.x) * 0.55, y: middle.y + (hinge.y - middle.y) * 0.55)
        let path = Path { path in
            path.move(to: pt(top.x, top.y))
            path.addLine(to: pt(hinge.x + 0.03, hinge.y))
            path.addLine(to: pt(bottom.x, bottom.y))
            path.addQuadCurve(to: pt(top.x, top.y), control: pt(control.x, control.y))
            path.closeSubpath()
        }
        return path.fill(mouthColor).opacity(open > 0.02 ? 1 : 0)
    }

    /// The tongue and lower teeth, which sit behind the lower jaw's edge.
    @ViewBuilder
    private var lowerInside: some View {
        let rig = rig
        if kind == .frog {
            // A frog's tongue comes out to meet the food.
            let out = min(max((open - 0.35) / 0.65, 0), 1)
            stroked(width: 0.06) { path in
                path.move(to: pt(0.46, rig.mouthY - 0.01))
                path.addQuadCurve(
                    to: pt(0.34 - 0.30 * out, rig.mouthY - 0.035 - 0.05 * out),
                    control: pt(0.30 - 0.10 * out, rig.mouthY + 0.02))
            }
            .fill(tongueColor)
            .opacity(reveal)
        } else {
            ellipse(rig.tongue.0, rig.mouthY - 0.005, rig.tongue.1, 0.085).fill(tongueColor).opacity(reveal)
        }
        teeth(rig.lowerTeeth, down: false).opacity(reveal)
    }

    private func teeth(_ spec: (CGFloat, CGFloat, Int, CGFloat), down: Bool) -> some View {
        let (first, last, count, height) = spec
        let y = rig.mouthY + (down ? -0.012 : 0.012)
        let path = Path { path in
            guard count > 0 else { return }
            let width = (last - first) / CGFloat(count)
            for index in 0..<count {
                let x = first + width * CGFloat(index)
                if kind == .monster {
                    // Blunt, square teeth.
                    let rect = CGRect(x: (x + width * 0.1) * s, y: (down ? y : y - height) * s, width: width * 0.8 * s, height: height * s)
                    path.addRoundedRect(in: rect, cornerSize: CGSize(width: 0.015 * s, height: 0.015 * s))
                } else {
                    path.move(to: pt(x + width * 0.08, y))
                    path.addLine(to: pt(x + width / 2, y + (down ? height : -height)))
                    path.addLine(to: pt(x + width * 0.92, y))
                    path.closeSubpath()
                }
            }
        }
        return ZStack {
            path.stroke(palette.outline, style: StrokeStyle(lineWidth: 0.022 * s, lineJoin: .round))
            path.fill(Color.white)
        }
    }

    // MARK: Behind the body: tails, wings, far legs

    @ViewBuilder
    private var behind: some View {
        switch kind {
        case .dino:
            piece(polygon((0.72, 0.60), (0.78, 0.46), (0.84, 0.58)), palette.extra)
            piece(polygon((0.84, 0.57), (0.915, 0.43), (0.945, 0.54)), palette.extra)
            piece(smooth([(0.62, 0.62), (0.80, 0.60), (0.97, 0.49), (0.91, 0.70), (0.72, 0.87), (0.58, 0.86)]), palette.body, shaded: true)
            piece(ellipse(0.40, 0.93, 0.20, 0.08), palette.shade)
        case .dragon:
            // The wing: one arc out to the tip, two scallops back.
            piece(Path { path in
                path.move(to: pt(0.58, 0.54))
                path.addQuadCurve(to: pt(0.93, 0.17), control: pt(0.66, 0.24))
                path.addQuadCurve(to: pt(0.86, 0.42), control: pt(0.93, 0.31))
                path.addQuadCurve(to: pt(0.77, 0.60), control: pt(0.86, 0.52))
                path.addLine(to: pt(0.62, 0.64))
                path.closeSubpath()
            }, Color(red: 1.0, green: 0.70, blue: 0.46))
            piece(stroked(width: 0.075) { path in
                path.move(to: pt(0.66, 0.84))
                path.addCurve(to: pt(0.93, 0.62), control1: pt(0.84, 0.90), control2: pt(0.95, 0.80))
            }, palette.body)
            piece(polygon((0.865, 0.63), (0.93, 0.47), (0.995, 0.63)), palette.shade)
            piece(ellipse(0.42, 0.93, 0.20, 0.08), palette.shade)
        case .frog:
            piece(ellipse(0.27, 0.93, 0.20, 0.065), palette.shade)
        case .shark:
            piece(polygon((0.79, 0.55), (0.975, 0.33), (0.92, 0.555), (0.985, 0.78), (0.79, 0.63)), palette.body, shaded: true)
            piece(curve((0.46, 0.34), (0.69, 0.11), (0.70, 0.40), bend: (0.53, 0.17), back: (0.66, 0.26)), palette.body, shaded: true)
        case .cat:
            piece(stroked(width: 0.085) { path in
                path.move(to: pt(0.70, 0.88))
                path.addCurve(to: pt(0.90, 0.50), control1: pt(0.93, 0.90), control2: pt(1.0, 0.66))
            }, palette.body)
            piece(stroked(width: 0.085) { path in
                path.move(to: pt(0.925, 0.57))
                path.addQuadCurve(to: pt(0.90, 0.50), control: pt(0.93, 0.53))
            }, palette.shade)
        case .monster:
            piece(ellipse(0.34, 0.93, 0.22, 0.085), palette.shade)
            piece(ellipse(0.62, 0.93, 0.22, 0.085), palette.shade)
        }
    }

    // MARK: Body

    @ViewBuilder
    private var bodyParts: some View {
        switch kind {
        case .dino:
            let torso = smooth([(0.44, 0.50), (0.56, 0.42), (0.70, 0.46), (0.75, 0.64), (0.72, 0.82), (0.58, 0.91),
                                (0.42, 0.90), (0.33, 0.76), (0.35, 0.60)])
            piece(torso, palette.body, shaded: true)
            ellipse(0.39, 0.75, 0.24, 0.34).fill(palette.belly).clipShape(torso)
            bellyRidges(x: 0.33, to: 0.47, ys: [0.70, 0.77, 0.84]).clipShape(torso)
            piece(ellipse(0.61, 0.80, 0.25, 0.25), palette.body, shaded: true)
            piece(ellipse(0.54, 0.925, 0.27, 0.085), palette.body)
        case .dragon:
            let torso = smooth([(0.46, 0.52), (0.57, 0.42), (0.69, 0.47), (0.73, 0.64), (0.71, 0.80), (0.59, 0.91),
                                (0.44, 0.90), (0.36, 0.78), (0.38, 0.62)])
            piece(torso, palette.body, shaded: true)
            ellipse(0.41, 0.75, 0.22, 0.34).fill(palette.belly).clipShape(torso)
            bellyRidges(x: 0.36, to: 0.48, ys: [0.70, 0.77, 0.84]).clipShape(torso)
            piece(ellipse(0.60, 0.81, 0.23, 0.23), palette.body, shaded: true)
            piece(ellipse(0.54, 0.925, 0.25, 0.085), palette.body)
        case .frog:
            let torso = smooth([(0.32, 0.60), (0.55, 0.50), (0.78, 0.58), (0.86, 0.76), (0.76, 0.90), (0.42, 0.91), (0.26, 0.80)])
            piece(torso, palette.body, shaded: true)
            ellipse(0.36, 0.80, 0.34, 0.30).fill(palette.belly).clipShape(torso)
            ellipse(0.74, 0.62, 0.05, 0.04).fill(palette.extra.opacity(0.7))
            ellipse(0.66, 0.57, 0.035, 0.028).fill(palette.extra.opacity(0.7))
            // The folded hind leg and its long foot.
            piece(ellipse(0.69, 0.80, 0.31, 0.23), palette.body, shaded: true)
            piece(ellipse(0.62, 0.93, 0.36, 0.07), palette.body)
            piece(stroked(width: 0.075) { path in
                path.move(to: pt(0.40, 0.74))
                path.addLine(to: pt(0.36, 0.90))
            }, palette.body)
            piece(ellipse(0.33, 0.93, 0.18, 0.065), palette.body)
        case .shark:
            let trunk = smooth([(0.50, 0.33), (0.66, 0.36), (0.80, 0.50), (0.84, 0.59), (0.78, 0.69), (0.62, 0.77),
                                (0.48, 0.77), (0.44, 0.55)])
            piece(trunk, palette.body, shaded: true)
            ellipse(0.60, 0.80, 0.52, 0.26).fill(palette.belly).clipShape(trunk)
            Path { path in
                for x in [0.715, 0.75, 0.785] as [CGFloat] {
                    path.move(to: pt(x, 0.50))
                    path.addQuadCurve(to: pt(x + 0.005, 0.60), control: pt(x - 0.02, 0.55))
                }
            }
            .stroke(palette.outline.opacity(0.55), style: StrokeStyle(lineWidth: 0.016 * s, lineCap: .round))
        case .cat:
            let torso = smooth([(0.48, 0.54), (0.61, 0.46), (0.74, 0.60), (0.79, 0.80), (0.69, 0.91), (0.45, 0.91),
                                (0.37, 0.80), (0.40, 0.64)])
            piece(torso, palette.body, shaded: true)
            ellipse(0.42, 0.76, 0.20, 0.32).fill(palette.belly).clipShape(torso)
            Path { path in
                for y in [0.62, 0.69, 0.76] as [CGFloat] {
                    path.move(to: pt(0.80, y))
                    path.addLine(to: pt(0.70, y + 0.02))
                }
            }
            .stroke(palette.shade, style: StrokeStyle(lineWidth: 0.034 * s, lineCap: .round))
            .clipShape(torso)
            piece(ellipse(0.63, 0.925, 0.27, 0.08), palette.body)
            piece(stroked(width: 0.085) { path in
                path.move(to: pt(0.45, 0.70))
                path.addLine(to: pt(0.43, 0.89))
            }, palette.body)
            piece(ellipse(0.41, 0.925, 0.17, 0.07), palette.belly)
        case .monster:
            EmptyView()
        }
    }

    private func bellyRidges(x: CGFloat, to end: CGFloat, ys: [CGFloat]) -> some View {
        Path { path in
            for y in ys {
                path.move(to: pt(x, y))
                path.addQuadCurve(to: pt(end, y + 0.005), control: pt((x + end) / 2, y + 0.03))
            }
        }
        .stroke(palette.shade.opacity(0.5), style: StrokeStyle(lineWidth: 0.014 * s, lineCap: .round))
    }

    /// What is drawn on the lower jaw. The monster's lower jaw is its whole body.
    @ViewBuilder
    private var lowerMarkings: some View {
        if kind == .monster {
            let jaw = smooth(rig.lower)
            ellipse(0.38, 0.80, 0.34, 0.24).fill(palette.belly).clipShape(jaw)
        }
    }

    // MARK: Head

    /// Horns, plates and the far ear: they turn with the head and sit behind it.
    @ViewBuilder
    private var headBack: some View {
        switch kind {
        case .dino:
            piece(polygon((0.55, 0.18), (0.625, 0.045), (0.68, 0.21)), palette.extra)
            piece(polygon((0.66, 0.25), (0.765, 0.165), (0.735, 0.32)), palette.extra)
        case .dragon:
            piece(curve((0.50, 0.22), (0.70, 0.02), (0.62, 0.26), bend: (0.53, 0.06), back: (0.68, 0.16)), palette.shade)
            piece(curve((0.56, 0.21), (0.84, 0.10), (0.68, 0.30), bend: (0.66, 0.08), back: (0.78, 0.22)), palette.extra)
            piece(polygon((0.66, 0.33), (0.80, 0.33), (0.70, 0.43)), palette.shade)
        case .frog, .shark:
            EmptyView()
        case .cat:
            piece(polygon((0.35, 0.22), (0.385, 0.045), (0.50, 0.19)), palette.shade)
        case .monster:
            piece(polygon((0.36, 0.23), (0.335, 0.07), (0.47, 0.20)), palette.extra)
            piece(polygon((0.59, 0.21), (0.665, 0.065), (0.72, 0.25)), palette.extra)
        }
    }

    private var headPiece: some View {
        let head = smooth(rig.upper)
        return ZStack {
            if kind == .frog {
                // The eye dome shares the head's outline.
                pieces([head, ellipse(rig.eye.0, rig.eye.1 + 0.005, 0.25, 0.25)], palette.body)
            } else {
                piece(head, palette.body, shaded: true)
            }
            headMarkings.clipShape(head)
            ellipse(rig.upper[2].0 - 0.08, rig.upper[2].1 + 0.065, 0.20, 0.06)
                .fill(Color.white.opacity(0.28))
                .clipShape(head)
        }
    }

    /// Lighter patches and stripes, clipped to the head.
    @ViewBuilder
    private var headMarkings: some View {
        switch kind {
        case .dino:
            ellipse(0.22, 0.47, 0.50, 0.20).fill(Color(red: 0.66, green: 0.91, blue: 0.62))
        case .dragon:
            ellipse(0.24, 0.45, 0.46, 0.18).fill(Color(red: 1.0, green: 0.64, blue: 0.50))
        case .frog:
            ellipse(0.20, 0.38, 0.045, 0.035).fill(palette.extra.opacity(0.7))
        case .shark:
            ellipse(0.30, 0.66, 0.60, 0.20).fill(palette.belly)
        case .cat:
            ellipse(0.24, 0.47, 0.30, 0.20).fill(palette.belly)
            Path { path in
                for (x, y) in [(0.52, 0.15), (0.60, 0.19), (0.67, 0.25)] as [(CGFloat, CGFloat)] {
                    path.move(to: pt(x, y))
                    path.addLine(to: pt(x - 0.035, y + 0.085))
                }
            }
            .stroke(palette.shade, style: StrokeStyle(lineWidth: 0.034 * s, lineCap: .round))
        case .monster:
            ellipse(0.62, 0.30, 0.07, 0.055).fill(palette.shade.opacity(0.8))
            ellipse(0.70, 0.40, 0.05, 0.04).fill(palette.shade.opacity(0.8))
            ellipse(0.55, 0.42, 0.04, 0.032).fill(palette.shade.opacity(0.8))
        }
    }

    /// Nostrils, noses, whiskers, the near ear and the blush.
    @ViewBuilder
    private var headFront: some View {
        let rig = rig
        ellipse(rig.eye.0 - 0.02, rig.mouthY - 0.065, 0.10, 0.06)
            .fill(blush.opacity(0.75))
            .opacity(kind == .frog ? 0 : 1)
        switch kind {
        case .dino:
            ellipse(0.13, 0.335, 0.026, 0.032).fill(palette.outline.opacity(0.75))
            // A brow ridge gives the dinosaur its look.
            Path { path in
                path.move(to: pt(0.355, 0.215))
                path.addQuadCurve(to: pt(0.51, 0.205), control: pt(0.43, 0.165))
            }
            .stroke(palette.outline, style: StrokeStyle(lineWidth: 0.026 * s, lineCap: .round))
        case .dragon:
            ellipse(0.155, 0.36, 0.024, 0.03).fill(palette.outline.opacity(0.75))
        case .frog:
            ellipse(0.13, 0.455, 0.018, 0.018).fill(palette.outline.opacity(0.6))
            ellipse(0.30, 0.47, 0.10, 0.055).fill(blush.opacity(0.75))
        case .shark:
            ellipse(0.135, 0.515, 0.02, 0.02).fill(palette.outline.opacity(0.6))
        case .cat:
            piece(polygon((0.52, 0.21), (0.615, 0.02), (0.70, 0.26)), palette.body)
            polygon((0.565, 0.20), (0.615, 0.085), (0.665, 0.225)).fill(palette.extra)
            piece(polygon((0.165, 0.365), (0.215, 0.36), (0.185, 0.405)), palette.extra, line: 0.03)
            Path { path in
                path.move(to: pt(0.27, 0.415))
                path.addLine(to: pt(0.08, 0.39))
                path.move(to: pt(0.27, 0.44))
                path.addLine(to: pt(0.09, 0.46))
            }
            .stroke(palette.outline.opacity(0.55), style: StrokeStyle(lineWidth: 0.013 * s, lineCap: .round))
        case .monster:
            EmptyView()
        }
    }

    private var eye: some View {
        let rig = rig
        let x = rig.eye.0 + look.width * 0.012
        let y = rig.eye.1 + look.height * 0.012
        let width = rig.eyeSize * (1 + 0.08 * open)
        return ZStack {
            if happy {
                Path { path in
                    path.move(to: pt(x - width * 0.5, y + width * 0.2))
                    path.addQuadCurve(to: pt(x + width * 0.5, y + width * 0.2), control: pt(x, y - width * 0.7))
                }
                .stroke(ink, style: StrokeStyle(lineWidth: 0.036 * s, lineCap: .round))
            } else {
                let height = width * 1.3 * (1 - 0.92 * blink)
                let shape = ellipse(x, y, width, height)
                shape.fill(ink)
                // The iris shows as a colored crescent in the lower half.
                ellipse(x + look.width * 0.012, y + height * 0.2 + look.height * 0.012, width * 0.82, height * 0.72)
                    .fill(palette.iris)
                    .clipShape(shape)
                ellipse(x + look.width * 0.018, y + height * 0.04 + look.height * 0.018, width * 0.5, height * 0.5)
                    .fill(ink)
                    .clipShape(shape)
                ellipse(x - width * 0.2 + look.width * 0.01, y - height * 0.22, width * 0.4, height * 0.3)
                    .fill(Color.white)
                    .clipShape(shape)
                ellipse(x + width * 0.22, y + height * 0.26, width * 0.17, height * 0.13)
                    .fill(Color.white.opacity(0.9))
                    .clipShape(shape)
            }
        }
    }

    // MARK: In front of everything: arms and fins

    @ViewBuilder
    private var front: some View {
        switch kind {
        case .dino, .dragon:
            arm(at: (kind == .dino ? 0.385 : 0.41, 0.69), length: 0.14)
        case .cat, .frog:
            EmptyView()
        case .shark:
            piece(curve((0.57, 0.71), (0.70, 0.93), (0.72, 0.72), bend: (0.57, 0.85), back: (0.75, 0.84)), palette.body, shaded: true)
                .rotationEffect(.degrees(Double(-22 * open)), anchor: UnitPoint(x: 0.64, y: 0.71))
        case .monster:
            arm(at: (0.30, 0.74), length: 0.16)
        }
    }

    /// A short arm that reaches for the food as the mouth opens.
    private func arm(at shoulder: (CGFloat, CGFloat), length: CGFloat) -> some View {
        piece(ellipse(shoulder.0, shoulder.1 + length * 0.4, 0.075, length), palette.body)
            .rotationEffect(.degrees(Double(42 + 34 * open)), anchor: UnitPoint(x: shoulder.0, y: shoulder.1))
    }

    // MARK: Helpers

    private func pt(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
        CGPoint(x: x * s, y: y * s)
    }

    /// A point after turning it around the jaw hinge. Positive degrees lift the snout.
    private func turned(_ point: (CGFloat, CGFloat), by degrees: CGFloat) -> CGPoint {
        let angle = degrees * .pi / 180
        let dx = point.0 - rig.hinge.0
        let dy = point.1 - rig.hinge.1
        return CGPoint(
            x: rig.hinge.0 + dx * cos(angle) - dy * sin(angle),
            y: rig.hinge.1 + dx * sin(angle) + dy * cos(angle))
    }

    private func ellipse(_ cx: CGFloat, _ cy: CGFloat, _ w: CGFloat, _ h: CGFloat) -> Path {
        Path(ellipseIn: CGRect(x: (cx - w / 2) * s, y: (cy - h / 2) * s, width: w * s, height: h * s))
    }

    /// A closed curve that runs smoothly through every point (a Catmull-Rom spline).
    private func smooth(_ points: [(CGFloat, CGFloat)]) -> Path {
        let count = points.count
        func at(_ index: Int) -> CGPoint {
            let point = points[((index % count) + count) % count]
            return pt(point.0, point.1)
        }
        return Path { path in
            guard count > 2 else { return }
            path.move(to: at(0))
            for index in 0..<count {
                let before = at(index - 1), from = at(index), to = at(index + 1), after = at(index + 2)
                path.addCurve(
                    to: to,
                    control1: CGPoint(x: from.x + (to.x - before.x) / 6, y: from.y + (to.y - before.y) / 6),
                    control2: CGPoint(x: to.x - (after.x - from.x) / 6, y: to.y - (after.y - from.y) / 6))
            }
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

    /// A horn or fin: from `start` out to `tip` along one curve, and back to `end` along another.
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
    private func piece(_ path: Path, _ color: Color, shaded: Bool = false, line: CGFloat = 0.05) -> some View {
        ZStack {
            path.stroke(palette.outline, style: StrokeStyle(lineWidth: line * s, lineCap: .round, lineJoin: .round))
            if shaded {
                path.fill(palette.shade)
                path.offsetBy(dx: -0.025 * s, dy: -0.035 * s).fill(color).clipShape(path)
            } else {
                path.fill(color)
            }
        }
        .frame(width: s, height: s)
    }

    /// Several shapes that share one outline, as if they were one shape.
    private func pieces(_ paths: [Path], _ color: Color) -> some View {
        ZStack {
            ForEach(paths.indices, id: \.self) { index in
                paths[index].stroke(palette.outline, style: StrokeStyle(lineWidth: 0.05 * s, lineJoin: .round))
            }
            ForEach(paths.indices, id: \.self) { index in
                paths[index].fill(color)
            }
        }
    }

    /// A group of pieces the size of the whole drawing, so it can turn around the hinge.
    private func layer<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        ZStack { content() }.frame(width: s, height: s)
    }
}
