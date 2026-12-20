import AppKit
import Combine

enum PanelPosition: String, CaseIterable, Sendable {
    case buddy
    case cursor
    case menuBar

    var title: String {
        switch self {
        case .buddy: return L("Next to the buddy")
        case .cursor: return L("At the cursor")
        case .menuBar: return L("Under the menu bar icon")
        }
    }
}

enum AppearanceMode: String, CaseIterable, Sendable {
    case system
    case light
    case dark

    var title: String {
        switch self {
        case .system: return L("Match system")
        case .light: return L("Light")
        case .dark: return L("Dark")
        }
    }

    var appearance: NSAppearance? {
        switch self {
        case .system: return nil
        case .light: return NSAppearance(named: .aqua)
        case .dark: return NSAppearance(named: .darkAqua)
        }
    }
}

/// An app whose copies are never recorded.
struct IgnoredApp: Codable, Hashable, Identifiable, Sendable {
    var bundleID: String
    var name: String

    var id: String { bundleID }
}

/// User preferences, stored in the app's own `UserDefaults` domain.
@MainActor
final class AppSettings: ObservableObject {
    private enum Key {
        static let hotKey = "hotKey"
        static let screenshotFolder = "screenshotFolderOverride"
        static let historyLimit = "clipboardHistoryLimit"
        static let clipboardExpiryDays = "clipboardExpiryDays"
        static let screenshotExpiryDays = "screenshotExpiryDays"
        static let ignoredApps = "ignoredApps"
        static let panelPosition = "panelPosition"
        static let appearance = "appearance"
        static let notifyOnScreenshot = "notifyOnScreenshot"
        static let capturePaused = "clipboardCapturePaused"
        static let maxImageMegabytes = "maxClipboardImageMegabytes"
        static let hasLaunchedBefore = "hasLaunchedBefore"
        static let buddyEnabled = "buddyEnabled"
        static let buddyKind = "buddyKind"
        static let buddySize = "buddySize"
        static let buddyOrigin = "buddyOrigin"
    }

    private let defaults: UserDefaults

    @Published var hotKey: KeyCombo {
        didSet { defaults.set(try? JSONEncoder().encode(hotKey), forKey: Key.hotKey) }
    }

    /// Nil means "follow the system screenshot location".
    @Published var screenshotFolderOverride: String? {
        didSet { defaults.set(screenshotFolderOverride, forKey: Key.screenshotFolder) }
    }

    @Published var historyLimit: Int {
        didSet { defaults.set(historyLimit, forKey: Key.historyLimit) }
    }

    /// Zero means clipboard entries never expire.
    @Published var clipboardExpiryDays: Int {
        didSet { defaults.set(clipboardExpiryDays, forKey: Key.clipboardExpiryDays) }
    }

    /// Zero means screenshot entries never expire.
    @Published var screenshotExpiryDays: Int {
        didSet { defaults.set(screenshotExpiryDays, forKey: Key.screenshotExpiryDays) }
    }

    @Published var ignoredApps: [IgnoredApp] {
        didSet { defaults.set(try? JSONEncoder().encode(ignoredApps), forKey: Key.ignoredApps) }
    }

    @Published var panelPosition: PanelPosition {
        didSet { defaults.set(panelPosition.rawValue, forKey: Key.panelPosition) }
    }

    @Published var appearance: AppearanceMode {
        didSet { defaults.set(appearance.rawValue, forKey: Key.appearance) }
    }

    @Published var notifyOnScreenshot: Bool {
        didSet { defaults.set(notifyOnScreenshot, forKey: Key.notifyOnScreenshot) }
    }

    @Published var isCapturePaused: Bool {
        didSet { defaults.set(isCapturePaused, forKey: Key.capturePaused) }
    }

    /// Clipboard images larger than this are stored as a reduced preview only.
    @Published var maxImageMegabytes: Int {
        didSet { defaults.set(maxImageMegabytes, forKey: Key.maxImageMegabytes) }
    }

    /// Whether the character is shown on screen.
    @Published var buddyEnabled: Bool {
        didSet { defaults.set(buddyEnabled, forKey: Key.buddyEnabled) }
    }

    @Published var buddyKind: BuddyKind {
        didSet { defaults.set(buddyKind.rawValue, forKey: Key.buddyKind) }
    }

    @Published var buddySize: BuddySize {
        didSet { defaults.set(buddySize.rawValue, forKey: Key.buddySize) }
    }

    /// Where the user dragged the buddy's window. Nil until it has been moved.
    var buddyOrigin: NSPoint? {
        get { defaults.string(forKey: Key.buddyOrigin).map(NSPointFromString) }
        set { defaults.set(newValue.map(NSStringFromPoint), forKey: Key.buddyOrigin) }
    }

    var hasLaunchedBefore: Bool {
        get { defaults.bool(forKey: Key.hasLaunchedBefore) }
        set { defaults.set(newValue, forKey: Key.hasLaunchedBefore) }
    }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        hotKey = defaults.data(forKey: Key.hotKey)
            .flatMap { try? JSONDecoder().decode(KeyCombo.self, from: $0) } ?? .default
        screenshotFolderOverride = defaults.string(forKey: Key.screenshotFolder)
        historyLimit = defaults.object(forKey: Key.historyLimit) as? Int ?? ExpiryPolicy.defaultHistoryLimit
        clipboardExpiryDays = defaults.object(forKey: Key.clipboardExpiryDays) as? Int ?? ExpiryPolicy.defaultClipboardDays
        screenshotExpiryDays = defaults.object(forKey: Key.screenshotExpiryDays) as? Int ?? ExpiryPolicy.defaultScreenshotDays
        ignoredApps = defaults.data(forKey: Key.ignoredApps)
            .flatMap { try? JSONDecoder().decode([IgnoredApp].self, from: $0) } ?? []
        panelPosition = PanelPosition(rawValue: defaults.string(forKey: Key.panelPosition) ?? "") ?? .buddy
        appearance = AppearanceMode(rawValue: defaults.string(forKey: Key.appearance) ?? "") ?? .system
        notifyOnScreenshot = defaults.bool(forKey: Key.notifyOnScreenshot)
        isCapturePaused = defaults.bool(forKey: Key.capturePaused)
        maxImageMegabytes = defaults.object(forKey: Key.maxImageMegabytes) as? Int ?? 20
        buddyEnabled = defaults.object(forKey: Key.buddyEnabled) as? Bool ?? true
        buddyKind = BuddyKind(rawValue: defaults.string(forKey: Key.buddyKind) ?? "") ?? .dino
        buddySize = BuddySize(rawValue: defaults.string(forKey: Key.buddySize) ?? "") ?? .medium
    }

    var expiryPolicy: ExpiryPolicy {
        ExpiryPolicy(clipboardDays: clipboardExpiryDays, screenshotDays: screenshotExpiryDays)
    }

    var ignoredBundleIDs: Set<String> {
        Set(ignoredApps.map(\.bundleID))
    }

    var maxImageBytes: Int {
        max(1, maxImageMegabytes) * 1_048_576
    }

    var screenshotFolder: URL {
        ScreenshotLocation.resolve(override: screenshotFolderOverride)
    }
}

/// Runtime state that Preferences shows but that is not a stored preference.
@MainActor
final class AppStatus: ObservableObject {
    @Published var screenshotFolder: URL
    @Published var isScreenshotFolderReadable = true
    @Published var hotKeyRegistrationFailed = false

    init(screenshotFolder: URL) {
        self.screenshotFolder = screenshotFolder
    }
}
