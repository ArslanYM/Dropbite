import AppKit
import ServiceManagement
import SwiftUI

/// Owns the Preferences window.
@MainActor
final class PreferencesWindowController: NSObject, NSWindowDelegate {
    private let settings: AppSettings
    private let status: AppStatus
    private let core: DropbiteCore
    private let onRetryScreenshotFolder: () -> Void
    private let onHotKeyRecording: (Bool) -> Void
    private var window: NSWindow?

    init(
        settings: AppSettings,
        status: AppStatus,
        core: DropbiteCore,
        onRetryScreenshotFolder: @escaping () -> Void,
        onHotKeyRecording: @escaping (Bool) -> Void
    ) {
        self.settings = settings
        self.status = status
        self.core = core
        self.onRetryScreenshotFolder = onRetryScreenshotFolder
        self.onHotKeyRecording = onHotKeyRecording
    }

    func show() {
        if window == nil {
            let actions = PreferencesActions(
                chooseScreenshotFolder: { [weak self] in self?.chooseScreenshotFolder() },
                retryScreenshotFolder: onRetryScreenshotFolder,
                addIgnoredApp: { [weak self] in self?.addIgnoredApp() },
                openDataFolder: { [weak self] in self?.open(folder: self?.core.paths.supportDirectory) },
                openCacheFolder: { [weak self] in self?.open(folder: self?.core.paths.cachesDirectory) },
                setHotKeyRecording: onHotKeyRecording)
            let view = PreferencesView(settings: settings, status: status, paths: core.paths, actions: actions)
            let window = NSWindow(contentViewController: NSHostingController(rootView: view))
            window.title = L("Dropbite Preferences")
            window.styleMask = [.titled, .closable, .miniaturizable]
            window.isReleasedWhenClosed = false
            window.delegate = self
            window.center()
            self.window = window
        }
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
    }

    func windowWillClose(_ notification: Notification) {
        // Make sure the hotkey is active again if the window closes mid-recording.
        onHotKeyRecording(false)
    }

    private func chooseScreenshotFolder() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = false
        panel.canCreateDirectories = true
        panel.directoryURL = status.screenshotFolder
        panel.prompt = L("Watch This Folder")
        panel.message = L("Choose the folder where your screenshots are saved.")
        guard panel.runModal() == .OK, let url = panel.url else { return }
        settings.screenshotFolderOverride = url.path
    }

    private func addIgnoredApp() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = false
        panel.canChooseFiles = true
        panel.allowsMultipleSelection = true
        panel.allowedContentTypes = [.application]
        panel.directoryURL = URL(fileURLWithPath: "/Applications", isDirectory: true)
        panel.prompt = L("Ignore")
        panel.message = L("Choose apps whose copies Dropbite should never record.")
        guard panel.runModal() == .OK else { return }
        for url in panel.urls {
            guard let bundle = Bundle(url: url), let bundleID = bundle.bundleIdentifier else { continue }
            guard !settings.ignoredApps.contains(where: { $0.bundleID == bundleID }) else { continue }
            let name = FileManager.default.displayName(atPath: url.path)
                .replacingOccurrences(of: ".app", with: "")
            settings.ignoredApps.append(IgnoredApp(bundleID: bundleID, name: name))
        }
    }

    private func open(folder: URL?) {
        guard let folder else { return }
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        NSWorkspace.shared.open(folder)
    }
}

/// Things the Preferences views ask the app to do.
struct PreferencesActions {
    var chooseScreenshotFolder: () -> Void
    var retryScreenshotFolder: () -> Void
    var addIgnoredApp: () -> Void
    var openDataFolder: () -> Void
    var openCacheFolder: () -> Void
    var setHotKeyRecording: (Bool) -> Void
}

/// Launch at login, through `SMAppService`.
@MainActor
enum LoginItem {
    static var isEnabled: Bool {
        SMAppService.mainApp.status == .enabled
    }

    /// Returns an error message when the system refused the change.
    static func setEnabled(_ enabled: Bool) -> String? {
        do {
            if enabled {
                if SMAppService.mainApp.status != .enabled {
                    try SMAppService.mainApp.register()
                }
            } else if SMAppService.mainApp.status == .enabled {
                try SMAppService.mainApp.unregister()
            }
            return nil
        } catch {
            return error.localizedDescription
        }
    }
}
