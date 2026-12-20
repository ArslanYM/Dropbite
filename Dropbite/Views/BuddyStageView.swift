import AppKit
import SwiftUI

/// What the buddy is doing right now. The window and the views read it; the
/// controller drives it from drags, drops and new screenshots.
@MainActor
final class BuddyModel: ObservableObject {
    @Published var kind: BuddyKind
    @Published var size: CGFloat

    /// 0 closed, 1 wide open.
    @Published private(set) var mouth: CGFloat = 0
    @Published private(set) var blink: CGFloat = 0
    @Published private(set) var look: CGSize = .zero
    @Published private(set) var isHappy = false
    /// The character's scale; it grows a little when it wants to be fed.
    @Published private(set) var scale: CGFloat = 1
    /// Points the character is lifted off the ground, for hops.
    @Published private(set) var lift: CGFloat = 0
    /// A short note that floats up after a meal, like "+2".
    @Published private(set) var crumb: String?
    /// New screenshots the user has not looked at yet.
    @Published var badge = 0
    /// Which way the character faces right now. It turns toward whatever is dragged.
    @Published private(set) var facesRight = false
    /// Which way it faces when nothing is happening: toward the middle of the screen.
    var restsFacingRight = false {
        didSet {
            if phase == .idle { facesRight = restsFacingRight }
        }
    }

    private enum Phase {
        case idle
        /// Something is being dragged somewhere on screen.
        case noticing
        /// The drag is over the buddy.
        case hungry
        case chewing
    }

    private var phase = Phase.idle
    private var sequence = 0
    private var blinkTimer: Timer?

    init(kind: BuddyKind, size: CGFloat) {
        self.kind = kind
        self.size = size
    }

    private var reduceMotion: Bool {
        NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
    }

    // MARK: - Drags

    func dragBegan() {
        guard phase == .idle else { return }
        phase = .noticing
        withAnimation(Theme.pop) {
            mouth = 0.3
            scale = 1.06
        }
        hop(height: 7)
    }

    /// Follows the dragged item with the eyes, and opens wider as it comes closer.
    /// - Parameters:
    ///   - offset: From the buddy's center to the pointer, y up, in points.
    func dragMoved(offset: CGSize) {
        guard phase == .noticing else { return }
        let distance = max(hypot(offset.width, offset.height), 1)
        let reach = min(distance / 60, 1)
        let closeness = 1 - min(max((distance - size) / 320, 0), 1)
        // Turn around only for something clearly on the other side, so it does not flicker.
        if abs(offset.width) > size * 0.4 {
            facesRight = offset.width > 0
        }
        withAnimation(Theme.smooth) {
            look = CGSize(width: offset.width / distance * reach, height: -offset.height / distance * reach)
            mouth = 0.3 + 0.4 * closeness
        }
    }

    func dragEntered() {
        guard phase != .chewing else { return }
        phase = .hungry
        withAnimation(Theme.pop) {
            mouth = 1
            scale = 1.14
            look = CGSize(width: 0, height: 0.5)
        }
    }

    func dragExited() {
        guard phase == .hungry else { return }
        phase = .noticing
        withAnimation(Theme.smooth) {
            mouth = 0.45
            scale = 1.06
        }
    }

    func dragEnded() {
        guard phase == .noticing || phase == .hungry else { return }
        relax()
    }

    private func relax() {
        phase = .idle
        withAnimation(Theme.smooth) {
            mouth = 0
            scale = 1
            look = .zero
        }
        facesRight = restsFacingRight
    }

    // MARK: - Eating

    /// Snaps the mouth shut, chews, smiles, and shows how many things went in.
    func eat(count: Int) {
        phase = .chewing
        sequence += 1
        let run = sequence
        let speed = Theme.motionSpeed
        crumb = nil

        withAnimation(.spring(response: 0.16, dampingFraction: 0.5).speed(speed)) {
            mouth = 0
            scale = 1.02
            look = .zero
        }
        Task { [weak self] in
            for _ in 0..<2 {
                guard await self?.step(run, after: 0.16, { $0.mouth = 0.26 }) == true else { return }
                guard await self?.step(run, after: 0.14, { $0.mouth = 0 }) == true else { return }
            }
            guard await self?.step(run, after: 0.1, {
                $0.isHappy = true
                $0.scale = 1
                $0.crumb = "+\(count)"
            }) == true else { return }
            self?.hop(height: 9)
            guard await self?.step(run, after: 1.3, {
                $0.isHappy = false
                $0.crumb = nil
            }) == true else { return }
            self?.phase = .idle
        }
    }

    /// Waits, then applies a change with a spring, unless a newer sequence has started.
    private func step(_ run: Int, after seconds: Double, _ change: @escaping (BuddyModel) -> Void) async -> Bool {
        try? await Task.sleep(nanoseconds: UInt64(seconds / Theme.motionSpeed * 1_000_000_000))
        guard run == sequence else { return false }
        withAnimation(Theme.pop) { change(self) }
        return true
    }

    // MARK: - Small gestures

    /// A hop, for a new screenshot or a finished meal.
    func hop(height: CGFloat = 10) {
        guard !reduceMotion else { return }
        withAnimation(.easeOut(duration: 0.14).speed(Theme.motionSpeed)) { lift = height }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.14 / Theme.motionSpeed) { [weak self] in
            withAnimation(.spring(response: 0.32, dampingFraction: 0.42).speed(Theme.motionSpeed)) {
                self?.lift = 0
            }
        }
    }

    /// Looks pleased for a moment, as when the user picks this character.
    func greet() {
        sequence += 1
        let run = sequence
        withAnimation(Theme.pop) { isHappy = true }
        hop()
        Task { [weak self] in
            _ = await self?.step(run, after: 0.9, { $0.isHappy = false })
        }
    }

    // MARK: - Blinking

    /// Blinks every few seconds. One short timer tick is all the buddy costs while idle.
    func startBlinking() {
        guard blinkTimer == nil, !reduceMotion else { return }
        let timer = Timer(timeInterval: 4.6, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.blinkOnce() }
        }
        timer.tolerance = 1.5
        RunLoop.main.add(timer, forMode: .common)
        blinkTimer = timer
    }

    func stopBlinking() {
        blinkTimer?.invalidate()
        blinkTimer = nil
    }

    func blinkOnce() {
        guard phase == .idle, !isHappy else { return }
        withAnimation(.easeIn(duration: 0.07).speed(Theme.motionSpeed)) { blink = 1 }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.11 / Theme.motionSpeed) { [weak self] in
            withAnimation(.easeOut(duration: 0.1).speed(Theme.motionSpeed)) { self?.blink = 0 }
        }
    }
}

/// The contents of the buddy's window: the character, its badge and its crumbs.
struct BuddyStageView: View {
    @ObservedObject var model: BuddyModel

    var body: some View {
        ZStack {
            BuddyArt(kind: model.kind, open: model.mouth, blink: model.blink, look: model.look, happy: model.isHappy,
                facesRight: model.facesRight)
                .frame(width: model.size, height: model.size)
                .scaleEffect(model.scale, anchor: .bottom)
                .offset(y: -model.lift)
                .overlay(alignment: .topTrailing) { badge }
                .overlay(alignment: .top) { crumb }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .animation(Theme.pop, value: model.badge)
        .animation(Theme.pop, value: model.kind)
    }

    @ViewBuilder
    private var badge: some View {
        if model.badge > 0 {
            Text("\(min(model.badge, 99))")
                .font(.system(size: max(10, model.size * 0.15), weight: .bold, design: .rounded))
                .foregroundStyle(.white)
                .padding(.horizontal, 5)
                .frame(minWidth: model.size * 0.27, minHeight: model.size * 0.27)
                .background(Capsule().fill(Color(red: 1.0, green: 0.27, blue: 0.33)))
                .overlay(Capsule().strokeBorder(.white, lineWidth: 1.5))
                .offset(x: 4, y: model.size * 0.1)
                .transition(.scale(scale: 0.2).combined(with: .opacity))
        }
    }

    @ViewBuilder
    private var crumb: some View {
        if let text = model.crumb {
            Text(text)
                .font(.system(size: max(12, model.size * 0.2), weight: .heavy, design: .rounded))
                .foregroundStyle(.white)
                .padding(.horizontal, 8)
                .padding(.vertical, 2)
                .background(Capsule().fill(BuddyPalette.of(model.kind).shade))
                .overlay(Capsule().strokeBorder(.white, lineWidth: 1.5))
                .offset(y: -model.size * 0.14)
                .transition(.asymmetric(
                    insertion: .offset(y: model.size * 0.3).combined(with: .opacity).combined(with: .scale(scale: 0.5)),
                    removal: .offset(y: -8).combined(with: .opacity)))
        }
    }
}
