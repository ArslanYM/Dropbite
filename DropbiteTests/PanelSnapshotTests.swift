import AppKit
import SwiftUI
import XCTest
@testable import Dropbite

/// Renders the panel and Preferences to PNG files, for the README and for checking
/// layout changes by eye, and records the frames of the demo video. Skipped unless a
/// destination is given; `Scripts/make-demo-video.sh` does that and writes `docs/assets/`.
@MainActor
final class PanelSnapshotTests: XCTestCase {
    private var paths: AppPaths!
    private var defaultsName: String!
    private var settings: AppSettings!
    private var core: DropbiteCore!
    private var outputDirectory: URL!
    private var folder: URL!

    override func setUp() async throws {
        guard let directory = ProcessInfo.processInfo.environment["DROPBITE_SNAPSHOT_DIR"], !directory.isEmpty else {
            throw XCTSkip("Set TEST_RUNNER_DROPBITE_SNAPSHOT_DIR to render snapshots")
        }
        outputDirectory = URL(fileURLWithPath: directory, isDirectory: true)
        try FileManager.default.createDirectory(at: outputDirectory, withIntermediateDirectories: true)

        paths = AppPaths.temporary()
        defaultsName = "dropbite-snapshots-\(UUID().uuidString)"
        settings = AppSettings(defaults: UserDefaults(suiteName: defaultsName)!)
        core = try DropbiteCore(paths: paths, settings: settings)
        folder = paths.supportDirectory.deletingLastPathComponent().appendingPathComponent("Desktop", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    }

    override func tearDown() async throws {
        core = nil
        if let defaultsName { UserDefaults().removePersistentDomain(forName: defaultsName) }
        if let paths { try? FileManager.default.removeItem(at: paths.supportDirectory.deletingLastPathComponent()) }
    }

    func testRenderPanelAndPreferences() async throws {
        try await populate()
        let model = PanelViewModel(core: core)

        for appearance in [NSAppearance.Name.aqua, .darkAqua] {
            let suffix = appearance == .aqua ? "light" : "dark"

            model.prepareForShow()
            try await settle()
            model.select(tab: .screenshots)
            try await warmThumbnails()
            try await settle()
            try render(PanelRootView(model: model), name: "panel-screenshots-\(suffix)", appearance: appearance)

            model.select(tab: .clipboard)
            try await settle()
            try render(PanelRootView(model: model), name: "panel-clipboard-\(suffix)", appearance: appearance)

            model.select(tab: .pinned)
            try await settle()
            try render(PanelRootView(model: model), name: "panel-pinned-\(suffix)", appearance: appearance)

            model.query = "invoice"
            try await settle()
            try render(PanelRootView(model: model), name: "panel-search-\(suffix)", appearance: appearance)
            model.query = ""
            try await settle()
        }

        let status = AppStatus(screenshotFolder: URL(fileURLWithPath: NSHomeDirectory() + "/Desktop"))
        let actions = PreferencesActions(
            chooseScreenshotFolder: {}, retryScreenshotFolder: {}, addIgnoredApp: {},
            openDataFolder: {}, openCacheFolder: {}, setHotKeyRecording: { _ in })
        settings.ignoredApps = [IgnoredApp(bundleID: "com.example.passwords", name: "Passwords")]
        try render(
            PreferencesView(settings: settings, status: status, paths: .standard(), actions: actions),
            name: "preferences", appearance: .aqua, size: NSSize(width: 560, height: 470), opaque: true)
    }

    /// Every character in every mood, on a light and a dark backdrop, plus one
    /// transparent image per character and mood for the website.
    func testRenderBuddies() throws {
        let moods: [(name: String, open: CGFloat, happy: Bool)] = [
            ("idle", 0, false), ("peek", 0.4, false), ("open", 1, false), ("happy", 0, true),
        ]
        for appearance in [NSAppearance.Name.aqua, .darkAqua] {
            let sheet = VStack(spacing: 18) {
                ForEach(BuddyKind.allCases) { kind in
                    HStack(spacing: 18) {
                        ForEach(moods, id: \.name) { mood in
                            BuddyArt(kind: kind, open: mood.open, happy: mood.happy)
                                .frame(width: 150, height: 150)
                        }
                        BuddyArt(kind: kind).frame(width: 40, height: 40)
                    }
                }
            }
            .padding(30)
            .background(Color(nsColor: Self.backdrop(for: appearance)))
            try render(
                sheet, name: "buddies-\(appearance == .aqua ? "light" : "dark")", appearance: appearance,
                size: NSSize(width: 150 * 4 + 40 + 18 * 4 + 60, height: 150 * CGFloat(BuddyKind.allCases.count) + 18 * CGFloat(BuddyKind.allCases.count - 1) + 60))
        }
        // The app icon: Rex on a soft tile, in the usual macOS icon proportions.
        let icon = ZStack {
            RoundedRectangle(cornerRadius: 185, style: .continuous)
                .fill(LinearGradient(
                    colors: [Color(red: 1.0, green: 0.97, blue: 0.86), Color(red: 1.0, green: 0.84, blue: 0.62)],
                    startPoint: .top, endPoint: .bottom))
                .frame(width: 824, height: 824)
                .shadow(color: .black.opacity(0.25), radius: 18, y: 12)
            BuddyArt(kind: .dino, open: 0.55, look: CGSize(width: 0, height: -0.3))
                .frame(width: 640, height: 640)
                .offset(y: 30)
        }
        .frame(width: 1_024, height: 1_024)
        try render(icon, name: "app-icon", appearance: .aqua, size: NSSize(width: 1_024, height: 1_024), scale: 1)

        for kind in BuddyKind.allCases {
            for mood in moods {
                try render(
                    BuddyArt(kind: kind, open: mood.open, happy: mood.happy).padding(16),
                    name: "buddy-\(kind.rawValue)-\(mood.name)", appearance: .aqua,
                    size: NSSize(width: 200, height: 200))
            }
        }
    }

    // MARK: - Sample content

    private func populate() async throws {
        let now = Date()
        let shots: [(name: String, text: String, hue: CGFloat, age: TimeInterval)] = [
            ("Screenshot 2026-12-20 at 14.02.11.png", "Invoice 48213\nAcme Corp\nTotal due $1,240", 0.58, 600),
            ("Screenshot 2026-12-20 at 11.42.40.png", "Flight KX7Q2P\nLisbon → Berlin\nGate B14", 0.08, 9_000),
            ("Screenshot 2026-12-20 at 09.15.02.png", "func search(_ query: String)\n  -> [Item]", 0.75, 18_000),
            ("Screenshot 2026-12-19 at 18.05.33.png", "Error: connection\nrefused on port 5432", 0.0, 93_600),
            ("Screenshot 2026-12-19 at 10.20.48.png", "Sprint review\nQ1 roadmap draft", 0.33, 120_000),
            ("Screenshot 2026-12-16 at 16.31.09.png", "Wi-Fi: guest-network\nPassword on the board", 0.48, 345_600),
        ]
        var files: [ScreenshotFile] = []
        for shot in shots {
            let url = folder.appendingPathComponent(shot.name)
            try Self.writeImage(text: shot.text, hue: shot.hue, to: url)
            files.append(ScreenshotFile(url: url, kind: .screenshot, createdAt: now.addingTimeInterval(-shot.age), byteSize: 0))
        }
        await core.handleScreenshotScan(.init(folder: folder, files: Array(files.dropFirst(2)), isInitial: true))
        await core.handleScreenshotScan(.init(folder: folder, files: files, isInitial: false))

        var snapshot = ClipboardSnapshot(types: [])
        let copies: [(text: String, app: String)] = [
            ("git rebase --interactive origin/main", "Terminal"),
            ("https://developer.apple.com/documentation/vision", "Safari"),
            ("Thanks for the update. I'll send the invoice for December on Monday morning.", "Mail"),
            ("#2D6FEA", "Figma"),
            ("SELECT id, title FROM items\nWHERE pinned = 1\nORDER BY created_at DESC;", "TablePlus"),
            ("Kreuzberg, 10997 Berlin", "Notes"),
        ]
        for copy in copies.reversed() {
            snapshot.string = copy.text
            snapshot.sourceAppName = copy.app
            await core.ingestClipboard(snapshot)
        }
        let imageURL = folder.appendingPathComponent("chart.png")
        try Self.writeImage(text: "Revenue\n▁▂▃▅▆▇", hue: 0.9, to: imageURL)
        var image = ClipboardSnapshot(types: [])
        image.imageData = try Data(contentsOf: imageURL)
        image.sourceAppName = "Preview"
        await core.ingestClipboard(image)

        let document = folder.appendingPathComponent("Contract draft.txt")
        try Data("Draft agreement between the parties.\n".utf8).write(to: document)
        await core.ingestDrop([
            DropPayload(content: .files([document])),
            DropPayload(content: .files([imageURL])),
            DropPayload(content: .link("https://github.com/ArslanYM/Dropbite")),
            DropPayload(content: .link("https://en.wikipedia.org/wiki/Tree_frog")),
            DropPayload(content: .link("https://github.com/ArslanYM/Dropbite/issues")),
            DropPayload(content: .text("Standup at 9:30. Demo the screenshot inbox and OCR search.")),
        ])
        if let first = try await core.store.items(in: .screenshots).first(where: { $0.title.contains("11.42.40") }) {
            await core.setPinned([first], pinned: true)
        }
        // Wait for OCR so the search screenshot has results.
        for _ in 0..<200 {
            if try await core.store.screenshotsAwaitingOCR().isEmpty { break }
            try await Task.sleep(nanoseconds: 100_000_000)
        }
    }

    /// Draws something that looks like a screenshot of an app window.
    private static func writeImage(text: String, hue: CGFloat, to url: URL) throws {
        let width = 1_200, height = 760
        let rep = try XCTUnwrap(NSBitmapImageRep(
            bitmapDataPlanes: nil, pixelsWide: width, pixelsHigh: height, bitsPerSample: 8, samplesPerPixel: 4,
            hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0))
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
        NSGradient(colors: [
            NSColor(calibratedHue: hue, saturation: 0.22, brightness: 0.98, alpha: 1),
            NSColor(calibratedHue: (hue + 0.08).truncatingRemainder(dividingBy: 1), saturation: 0.38, brightness: 0.9, alpha: 1),
        ])?.draw(in: NSRect(x: 0, y: 0, width: width, height: height), angle: -60)

        let window = NSRect(x: 110, y: 90, width: 980, height: 580)
        let shadow = NSShadow()
        shadow.shadowColor = NSColor.black.withAlphaComponent(0.22)
        shadow.shadowBlurRadius = 40
        shadow.shadowOffset = NSSize(width: 0, height: -16)
        shadow.set()
        NSColor.white.setFill()
        NSBezierPath(roundedRect: window, xRadius: 26, yRadius: 26).fill()
        NSShadow().set()

        for (index, color) in [NSColor.systemRed, .systemYellow, .systemGreen].enumerated() {
            color.setFill()
            NSBezierPath(ovalIn: NSRect(x: 146 + CGFloat(index) * 38, y: 612, width: 24, height: 24)).fill()
        }
        (text as NSString).draw(
            in: NSRect(x: 160, y: 250, width: 880, height: 320),
            withAttributes: [.font: NSFont.systemFont(ofSize: 70, weight: .semibold), .foregroundColor: NSColor(white: 0.1, alpha: 1)])
        NSColor(white: 0.9, alpha: 1).setFill()
        for (index, lineWidth) in [760, 620, 700].enumerated() {
            NSBezierPath(
                roundedRect: NSRect(x: 160, y: 210 - index * 38, width: lineWidth, height: 16),
                xRadius: 8, yRadius: 8).fill()
        }
        NSGraphicsContext.restoreGraphicsState()
        try XCTUnwrap(rep.representation(using: .png, properties: [:])).write(to: url)
    }

    // MARK: - Demo video frames

    /// Plays a short scripted session and writes one image per rendered frame, plus an
    /// ffmpeg concat list with real timings. `Scripts/make-demo-video.sh` turns them into
    /// the video on the website.
    ///
    /// The desktop, the Finder window and the pointer are drawn by `DemoStage`; the buddy
    /// and the panel are the app's real views, driven through the same model calls the
    /// app makes for a real drag.
    func testRecordDemoFrames() async throws {
        try await populate()
        try await warmThumbnails()
        let document = folder.appendingPathComponent("Trip plan.txt")
        try Data("Lisbon, three days. Book the tram tour.\n".utf8).write(to: document)

        // Animations run in slow motion while recording, so every frame can be captured;
        // the recorder divides its timestamps by the same factor.
        Theme.motionSpeed = 1 / FrameRecorder.slowdown
        defer {
            Theme.motionSpeed = 1
            Theme.buddy = .dino
        }
        for appearance in [NSAppearance.Name.aqua, .darkAqua] {
            let name = appearance == .aqua ? "light" : "dark"
            Theme.buddy = .dino
            let panel = PanelViewModel(core: core)
            let buddy = BuddyModel(kind: .dino, size: 96)
            let scene = DemoScene()
            let recorder = try FrameRecorder(
                view: DemoStage(scene: scene, buddy: buddy, panel: panel), size: DemoStage.size,
                appearance: appearance,
                directory: outputDirectory.appendingPathComponent("frames-\(name)", isDirectory: true))

            // Each scene sets a caption, then holds until it has had time to be read.
            func caption(_ text: String) async {
                await recorder.finishCue()
                withAnimation(Theme.smooth) { scene.caption = text }
                recorder.beginCue(text)
            }

            /// Carries what the pointer holds to the buddy and drops it in, the way the
            /// app sees a real drag: begin, move, enter, drop.
            func feed(from home: CGPoint, _ payload: DropPayload) async {
                scene.isCarrying = true
                buddy.dragBegan()
                await recorder.record(for: 0.5)
                let steps = 18
                for step in 1...steps {
                    let t = CGFloat(step) / CGFloat(steps)
                    let eased = t * t * (3 - 2 * t)
                    let point = CGPoint(
                        x: home.x + (DemoStage.dropPoint.x - home.x) * eased,
                        y: home.y + (DemoStage.dropPoint.y - home.y) * eased - sin(t * .pi) * 60)
                    withAnimation(.linear(duration: 0.1).speed(Theme.motionSpeed)) { scene.pointer = point }
                    buddy.dragMoved(offset: CGSize(
                        width: point.x - DemoStage.buddyCenter.x, height: DemoStage.buddyCenter.y - point.y))
                    if step == steps - 1 { buddy.dragEntered() }
                    await recorder.record(for: 0.1)
                }
                await recorder.record(for: 0.5)
                withAnimation(.easeIn(duration: 0.16).speed(Theme.motionSpeed)) { scene.isSwallowed = true }
                buddy.eat(count: 1)
                await core.ingestDrop([payload])
                await recorder.record(for: 2.2)
                scene.isCarrying = false
                scene.isSwallowed = false
            }

            await caption("Dropbite is a little buddy that lives on your screen.")
            await recorder.record(for: 0.8)
            buddy.blinkOnce()
            await recorder.record(for: 0.7)
            buddy.hop()

            // A file from the Finder window.
            await caption("Drag a file. It sees it coming and opens wide.")
            await scene.movePointer(to: DemoStage.fileHome, over: 0.6, recorder: recorder)
            await feed(from: DemoStage.fileHome, DropPayload(content: .files([document])))
            await caption("It chews, and the file is saved. The original stays where it was.")

            // A link from the browser's address bar.
            await caption("Links work too. Drag one from your browser.")
            scene.carriesLink = true
            await scene.movePointer(to: DemoStage.linkHome, over: 0.7, recorder: recorder)
            await feed(from: DemoStage.linkHome, DropPayload(content: .link(DemoStage.link)))
            scene.carriesLink = false

            // Click the buddy: the panel opens beside it, on what it is holding.
            await caption("Click the buddy. Everything is sorted: links, files, images, notes.")
            await scene.movePointer(to: DemoStage.buddyCenter, over: 0.4, recorder: recorder)
            // New screenshots would open the inbox first; here the meal is the news.
            _ = await core.consumeUnviewedScreenshots()
            panel.select(tab: .pinned)
            scene.isPanelVisible = true
            panel.prepareForShow()
            await recorder.record(for: 2.6)
            await caption("Press Return to copy one, or drag it back out into any app.")
            for direction in [MoveDirection.right, .right, .down] {
                panel.perform(.move(direction, extend: false))
                await recorder.record(for: 0.45)
            }
            await recorder.record(for: 0.6)
            scene.isPanelVisible = false
            panel.didHide()

            // A new screenshot: the buddy hops and shows a badge.
            await caption("Take a screenshot and the buddy catches it.")
            await scene.movePointer(to: CGPoint(x: 700, y: 520), over: 0.5, recorder: recorder)
            buddy.badge = 1
            buddy.hop()
            await recorder.record(for: 1.5)
            await scene.movePointer(to: DemoStage.buddyCenter, over: 0.5, recorder: recorder)
            buddy.badge = 0
            panel.select(tab: .screenshots)
            scene.isPanelVisible = true
            panel.prepareForShow()
            await caption("Your screenshots wait in an inbox, grouped by day.")
            await recorder.record(for: 1.6)
            for direction in [MoveDirection.right, .right, .down] {
                panel.perform(.move(direction, extend: false))
                await recorder.record(for: 0.4)
            }

            // A word that only appears inside a screenshot.
            await caption("Search finds the words inside a screenshot.")
            for character in "invoice" {
                panel.query.append(character)
                await recorder.record(for: 0.14)
            }
            await recorder.record(for: 1.8)
            panel.query = ""
            await recorder.record(for: 0.4)

            // Clipboard history.
            await caption("Everything you copy is kept too, except passwords.")
            panel.select(tab: .clipboard)
            await recorder.record(for: 1.6)
            for direction in [MoveDirection.right, .down] {
                panel.perform(.move(direction, extend: false))
                await recorder.record(for: 0.45)
            }

            // Close the panel and meet the rest of the family.
            await caption("Pick the character you like.")
            scene.isPanelVisible = false
            panel.didHide()
            await recorder.record(for: 0.4)
            for kind in [BuddyKind.dragon, .frog, .shark, .cat, .monster, .dino] {
                Theme.buddy = kind
                buddy.kind = kind
                buddy.greet()
                await recorder.record(for: 0.95)
            }

            await caption("Free, open source, and nothing ever leaves your Mac.")
            buddy.greet()
            await recorder.record(for: 1.2)
            await recorder.finishCue()
            withAnimation(Theme.smooth) { scene.caption = "" }
            await recorder.record(for: 0.8)

            try recorder.finish()
            // Leave the sample data as it was for the next appearance.
            let added = try await core.store.items(in: .pinned)
                .filter { $0.title.contains("Trip plan") || $0.text == DemoStage.link }
            await core.remove(added)
        }
    }

    /// Stills of the desktop scene, for the website and the README.
    func testRenderStage() async throws {
        try await populate()
        try await warmThumbnails()
        for appearance in [NSAppearance.Name.aqua, .darkAqua] {
            let name = appearance == .aqua ? "light" : "dark"
            let panel = PanelViewModel(core: core)
            let buddy = BuddyModel(kind: .dino, size: 96)
            let scene = DemoScene()
            scene.pointer = DemoStage.dropPoint
            scene.isCarrying = true
            buddy.dragBegan()
            buddy.dragEntered()
            try await settle()
            try render(
                DemoStage(scene: scene, buddy: buddy, panel: panel), name: "stage-feed-\(name)",
                appearance: appearance, size: DemoStage.size)

            scene.isCarrying = false
            buddy.dragEnded()
            scene.pointer = DemoStage.buddyCenter
            panel.select(tab: .screenshots)
            scene.isPanelVisible = true
            panel.prepareForShow()
            try await settle()
            try render(
                DemoStage(scene: scene, buddy: buddy, panel: panel), name: "stage-panel-\(name)",
                appearance: appearance, size: DemoStage.size)
            panel.didHide()
        }
    }

    // MARK: - Rendering

    /// The color of the website section the demo video sits in.
    static func backdrop(for appearance: NSAppearance.Name) -> NSColor {
        appearance == .darkAqua
            ? NSColor(srgbRed: 0.039, green: 0.039, blue: 0.039, alpha: 1)
            : NSColor(srgbRed: 0.961, green: 0.961, blue: 0.961, alpha: 1)
    }

    /// Generates every thumbnail up front, so no render shows a placeholder.
    private func warmThumbnails() async throws {
        for tab in PanelTab.allCases {
            for item in try await core.store.items(in: tab) {
                _ = await core.thumbnail(for: item)
            }
        }
    }

    /// Gives loading, thumbnails and animations time to finish.
    private func settle() async throws {
        try await Task.sleep(nanoseconds: 1_100_000_000)
    }

    /// Renders a view to a PNG. Panel renders keep their transparent margin and shadow.
    private func render<Content: View>(
        _ view: Content, name: String, appearance: NSAppearance.Name,
        size: NSSize = PanelMetrics.windowSize, opaque: Bool = false, scale: CGFloat = 2
    ) throws {
        let hosting = NSHostingView(rootView: view)
        hosting.frame = NSRect(origin: .zero, size: size)
        let window = NSWindow(
            contentRect: NSRect(x: -4_000, y: -4_000, width: size.width, height: size.height),
            styleMask: [.borderless], backing: .buffered, defer: false)
        window.appearance = NSAppearance(named: appearance)
        window.isOpaque = false
        window.backgroundColor = .clear
        window.contentView = hosting
        window.orderFrontRegardless()
        hosting.layoutSubtreeIfNeeded()
        RunLoop.main.run(until: Date().addingTimeInterval(0.8))

        let rep = try XCTUnwrap(Self.makeBitmap(size: size, scale: scale))
        if opaque {
            let context = try XCTUnwrap(NSGraphicsContext(bitmapImageRep: rep))
            NSGraphicsContext.saveGraphicsState()
            NSGraphicsContext.current = context
            NSAppearance(named: appearance)?.performAsCurrentDrawingAppearance {
                NSColor.windowBackgroundColor.setFill()
                NSRect(origin: .zero, size: size).fill()
            }
            NSGraphicsContext.restoreGraphicsState()
        }
        hosting.cacheDisplay(in: hosting.bounds, to: rep)
        window.orderOut(nil)

        let data = try XCTUnwrap(rep.representation(using: .png, properties: [:]))
        try data.write(to: outputDirectory.appendingPathComponent("\(name).png"))
    }

    fileprivate static func makeBitmap(size: NSSize, scale: CGFloat = 2) -> NSBitmapImageRep? {
        let rep = NSBitmapImageRep(
            bitmapDataPlanes: nil, pixelsWide: Int(size.width * scale), pixelsHigh: Int(size.height * scale),
            bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
            colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)
        rep?.size = size
        return rep
    }
}

/// Captures a live view frame by frame while the run loop keeps its animations going.
@MainActor
private final class FrameRecorder {
    private let hosting: NSView
    private let window: NSWindow
    private let directory: URL
    private let backdrop: NSColor
    private var entries: [(file: String, time: TimeInterval)] = []
    private let start = Date()
    private let encoders = DispatchGroup()
    private let encodeQueue = DispatchQueue(label: "dropbite.frame-encoder", qos: .userInitiated, attributes: .concurrent)

    /// How much slower than real time the session is played while recording.
    static let slowdown: Double = 10

    init<Content: View>(view: Content, size: NSSize, appearance: NSAppearance.Name, directory: URL) throws {
        self.directory = directory
        backdrop = PanelSnapshotTests.backdrop(for: appearance)
        try? FileManager.default.removeItem(at: directory)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)

        let hosting = NSHostingView(rootView: view)
        hosting.frame = NSRect(origin: .zero, size: size)
        window = NSWindow(
            contentRect: NSRect(x: -4_000, y: -4_000, width: size.width, height: size.height),
            styleMask: [.borderless], backing: .buffered, defer: false)
        window.appearance = NSAppearance(named: appearance)
        window.isOpaque = false
        window.backgroundColor = .clear
        window.contentView = hosting
        window.orderFrontRegardless()
        hosting.layoutSubtreeIfNeeded()
        self.hosting = hosting
    }

    /// Captures frames as fast as they render for `duration` seconds of the finished video.
    func record(for duration: TimeInterval) async {
        let end = Date().addingTimeInterval(duration * Self.slowdown)
        while Date() < end {
            capture()
            try? await Task.sleep(nanoseconds: 4_000_000)
        }
    }

    private func capture() {
        let size = hosting.bounds.size
        guard let rep = PanelSnapshotTests.makeBitmap(size: size, scale: 1.25),
              let context = NSGraphicsContext(bitmapImageRep: rep) else { return }
        let time = Date().timeIntervalSince(start) / Self.slowdown
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = context
        backdrop.setFill()
        NSRect(origin: .zero, size: size).fill()
        NSGraphicsContext.restoreGraphicsState()
        hosting.cacheDisplay(in: hosting.bounds, to: rep)
        let file = String(format: "frame-%05d.jpg", entries.count)
        let destination = directory.appendingPathComponent(file)
        entries.append((file, time))
        encodeQueue.async(group: encoders) {
            let data = rep.representation(using: .jpeg, properties: [.compressionFactor: 0.94])
            try? data?.write(to: destination)
        }
    }

    // MARK: Caption cues

    private var cues: [(time: TimeInterval, text: String)] = []

    private var now: TimeInterval { Date().timeIntervalSince(start) / Self.slowdown }

    /// Notes that the caption `text` appears now.
    func beginCue(_ text: String) {
        cues.append((now, text))
    }

    /// Keeps recording until the current caption has had time to be read.
    func finishCue() async {
        guard let cue = cues.last else { return }
        let words = Double(cue.text.split(separator: " ").count)
        let remaining = cue.time + words * 0.3 + 0.9 - now
        if remaining > 0 { await record(for: remaining) }
    }

    /// Writes the ffmpeg concat list, giving each frame the time it was really on screen,
    /// and the caption cues as "seconds<tab>sentence" lines.
    func finish() throws {
        let cueList = cues.map { String(format: "%.3f", $0.time) + "\t" + $0.text }.joined(separator: "\n") + "\n"
        try cueList.write(to: directory.appendingPathComponent("cues.txt"), atomically: true, encoding: .utf8)
        capture()
        encoders.wait()
        window.orderOut(nil)
        var list = "ffconcat version 1.0\n"
        for (index, entry) in entries.enumerated() {
            let next = index + 1 < entries.count ? entries[index + 1].time : entry.time + 0.04
            list += "file '\(entry.file)'\nduration \(String(format: "%.4f", max(0.001, next - entry.time)))\n"
        }
        if let last = entries.last { list += "file '\(last.file)'\n" }
        try list.write(to: directory.appendingPathComponent("frames.txt"), atomically: true, encoding: .utf8)
    }
}

/// The parts of the demo that are not Dropbite: where the pointer is and what it carries.
@MainActor
final class DemoScene: ObservableObject {
    @Published var pointer = CGPoint(x: 640, y: 520)
    @Published var isCarrying = false
    @Published var isSwallowed = false
    @Published var isPanelVisible = false
    /// One line that says what is happening. The video has no sound.
    @Published var caption = ""
    /// The pointer carries a link from the browser instead of the file.
    @Published var carriesLink = false

    fileprivate func movePointer(to point: CGPoint, over duration: Double, recorder: FrameRecorder) async {
        withAnimation(.easeInOut(duration: duration).speed(Theme.motionSpeed)) { pointer = point }
        await recorder.record(for: duration + 0.1)
    }
}

/// A stand-in desktop: wallpaper, a Finder-like window, the pointer and a dragged file.
/// The buddy and the panel on it are the app's real views.
struct DemoStage: View {
    @ObservedObject var scene: DemoScene
    let buddy: BuddyModel
    let panel: PanelViewModel
    @Environment(\.colorScheme) private var colorScheme

    static let size = NSSize(width: 1_280, height: 800)
    static let buddyCenter = CGPoint(x: 1_190, y: 712)
    static let buddyMouth = CGPoint(x: 1_190, y: 722)
    static let fileHome = CGPoint(x: 214, y: 268)
    /// Where the pointer lets go: just in front of the open mouth, so the mouth stays visible.
    static let dropPoint = CGPoint(x: 1_112, y: 668)
    static let linkHome = CGPoint(x: 760, y: 236)
    static let link = "https://en.wikipedia.org/wiki/Dinosaur"

    private var isDark: Bool { colorScheme == .dark }

    var body: some View {
        ZStack {
            LinearGradient(
                colors: isDark
                    ? [Color(red: 0.10, green: 0.11, blue: 0.20), Color(red: 0.22, green: 0.13, blue: 0.26)]
                    : [Color(red: 0.80, green: 0.90, blue: 0.99), Color(red: 0.99, green: 0.89, blue: 0.84)],
                startPoint: .topLeading, endPoint: .bottomTrailing)

            finderWindow
                .position(x: 330, y: 300)

            browserWindow
                .position(x: 860, y: 290)

            if scene.isPanelVisible {
                PanelRootView(model: panel)
                    .position(
                        x: Self.buddyCenter.x - 48 - 10 - PanelMetrics.width / 2,
                        y: Self.buddyCenter.y + 48 - PanelMetrics.height / 2)
            }

            BuddyStageView(model: buddy)
                .frame(width: 200, height: 200)
                .position(Self.buddyCenter)

            if scene.isCarrying {
                Group {
                    if scene.carriesLink {
                        linkChip
                    } else {
                        fileIcon(name: "Trip plan.txt", tint: .blue)
                    }
                }
                    .scaleEffect(scene.isSwallowed ? 0.15 : 0.9)
                    .opacity(scene.isSwallowed ? 0 : 0.95)
                    .position(
                        x: scene.isSwallowed ? Self.buddyMouth.x : scene.pointer.x + 6,
                        y: scene.isSwallowed ? Self.buddyMouth.y : scene.pointer.y + 4)
            }

            Image(nsImage: NSCursor.arrow.image)
                .position(x: scene.pointer.x + 6, y: scene.pointer.y + 9)

            if !scene.caption.isEmpty {
                Text(scene.caption)
                    .font(.system(size: 23, weight: .semibold, design: .rounded))
                    .foregroundStyle(.white)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 22)
                    .padding(.vertical, 12)
                    .background(Capsule(style: .continuous).fill(Color.black.opacity(0.82)))
                    .frame(maxWidth: 1_100)
                    .position(x: Self.size.width / 2, y: 78)
                    .id(scene.caption)
                    .transition(.opacity.combined(with: .scale(scale: 0.94)))
            }
        }
        .frame(width: Self.size.width, height: Self.size.height)
        .clipped()
    }

    private var linkChip: some View {
        HStack(spacing: 6) {
            Image(systemName: "link").font(.system(size: 11, weight: .bold))
            Text("en.wikipedia.org/wiki/Dinosaur").font(.system(size: 12, weight: .medium))
        }
        .foregroundStyle(Color.black.opacity(0.8))
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(Capsule().fill(Color.white))
        .overlay(Capsule().strokeBorder(Color.black.opacity(0.12)))
        .shadow(color: .black.opacity(0.18), radius: 4, y: 2)
    }

    /// A browser-like window with an address bar to drag a link from.
    private var browserWindow: some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                ForEach([Color.red, .yellow, .green], id: \.self) { color in
                    Circle().fill(color.opacity(0.9)).frame(width: 12, height: 12)
                }
                HStack(spacing: 6) {
                    Image(systemName: "lock.fill").font(.system(size: 9))
                    Text("en.wikipedia.org/wiki/Dinosaur").font(.system(size: 12))
                    Spacer(minLength: 0)
                }
                .foregroundStyle(.secondary)
                .padding(.horizontal, 10)
                .frame(height: 26)
                .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(Color.primary.opacity(0.07)))
            }
            .padding(.horizontal, 14)
            .frame(height: 44)
            Divider()
            VStack(alignment: .leading, spacing: 9) {
                Text("Dinosaur").font(.system(size: 22, weight: .semibold, design: .serif))
                ForEach([300, 330, 280, 310, 200] as [CGFloat], id: \.self) { width in
                    RoundedRectangle(cornerRadius: 3).fill(Color.primary.opacity(0.12)).frame(width: width, height: 7)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(18)
            Spacer(minLength: 0)
        }
        .frame(width: 400, height: 230)
        .background(isDark ? Color(white: 0.14) : Color.white)
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Color.primary.opacity(0.12)))
        .shadow(color: .black.opacity(0.22), radius: 24, y: 12)
    }

    private var finderWindow: some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                ForEach([Color.red, .yellow, .green], id: \.self) { color in
                    Circle().fill(color.opacity(0.9)).frame(width: 12, height: 12)
                }
                Spacer()
                Text("Documents").font(.system(size: 13, weight: .semibold))
                Spacer()
                Color.clear.frame(width: 52, height: 1)
            }
            .padding(.horizontal, 14)
            .frame(height: 40)
            Divider()
            LazyVGrid(columns: Array(repeating: GridItem(.fixed(104)), count: 4), spacing: 18) {
                fileIcon(name: "Trip plan.txt", tint: .blue).opacity(scene.isCarrying && !scene.carriesLink ? 0.3 : 1)
                fileIcon(name: "Budget.numbers", tint: .green)
                fileIcon(name: "Logo.png", tint: .orange)
                fileIcon(name: "Notes.md", tint: .purple)
                fileIcon(name: "Invoice.pdf", tint: .red)
                fileIcon(name: "Talk.key", tint: .teal)
            }
            .padding(.vertical, 22)
            Spacer(minLength: 0)
        }
        .frame(width: 480, height: 320)
        .background(isDark ? Color(white: 0.14) : Color.white)
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Color.primary.opacity(0.12)))
        .shadow(color: .black.opacity(0.22), radius: 24, y: 12)
    }

    private func fileIcon(name: String, tint: Color) -> some View {
        VStack(spacing: 6) {
            RoundedRectangle(cornerRadius: 7, style: .continuous)
                .fill(Color.white)
                .frame(width: 46, height: 58)
                .overlay(alignment: .top) {
                    VStack(alignment: .leading, spacing: 5) {
                        RoundedRectangle(cornerRadius: 2).fill(tint).frame(width: 22, height: 5)
                        ForEach(0..<4, id: \.self) { _ in
                            RoundedRectangle(cornerRadius: 2).fill(Color.black.opacity(0.14)).frame(width: 30, height: 3)
                        }
                    }
                    .padding(.top, 9)
                }
                .overlay(RoundedRectangle(cornerRadius: 7, style: .continuous).strokeBorder(Color.black.opacity(0.12)))
                .shadow(color: .black.opacity(0.14), radius: 3, y: 2)
            Text(name)
                .font(.system(size: 11, weight: .medium))
                .lineLimit(1)
        }
        .frame(width: 100)
    }
}
