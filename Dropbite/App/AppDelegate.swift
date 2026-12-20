import AppKit
import Combine

/// Builds the app at launch and connects its parts.
@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var settings: AppSettings!
    private var status: AppStatus!
    private var core: DropbiteCore!
    private var panelController: PanelController!
    private var statusItemController: StatusItemController!
    private var buddyController: BuddyController!
    private var preferencesController: PreferencesWindowController!
    private let screenshotWatcher = ScreenshotWatcher()
    private let clipboardWatcher = ClipboardWatcher()
    private let notifier = ScreenshotNotifier()
    private var cancellables = Set<AnyCancellable>()

    func applicationDidFinishLaunching(_ notification: Notification) {
        let settings = AppSettings()
        self.settings = settings
        status = AppStatus(screenshotFolder: settings.screenshotFolder)

        do {
            core = try DropbiteCore(paths: .standard(), settings: settings)
        } catch {
            presentFatalError(error)
            return
        }

        NSApp.appearance = settings.appearance.appearance
        NSApp.mainMenu = MainMenu.make()

        Theme.buddy = settings.buddyKind
        let model = PanelViewModel(core: core)
        model.buddyKind = settings.buddyKind
        panelController = PanelController(model: model, settings: settings)
        preferencesController = PreferencesWindowController(
            settings: settings, status: status, core: core,
            onRetryScreenshotFolder: { [weak self] in self?.restartScreenshotWatcher() },
            onHotKeyRecording: { [weak self] recording in self?.setHotKeySuspended(recording) })
        statusItemController = StatusItemController(
            settings: settings, core: core,
            onTogglePanel: { [weak self] in self?.panelController.toggle() },
            onOpenPanelForDrop: { [weak self] in self?.panelController.show(takingFocus: false) },
            onOpenPreferences: { [weak self] in self?.showPreferences() })

        buddyController = BuddyController(
            settings: settings, core: core,
            onTogglePanel: { [weak self] in self?.panelController.toggle() },
            makeMenu: { [weak self] in self?.statusItemController.makeMenu() ?? NSMenu() })

        panelController.statusItemFrame = { [weak self] in self?.statusItemController.buttonFrame }
        panelController.buddyFrame = { [weak self] in self?.buddyController.characterFrame }
        panelController.onShow = { [weak self] in self?.clipboardWatcher.noteActivity() }
        model.onOpenPreferences = { [weak self] in self?.showPreferences() }
        model.onDidWritePasteboard = { [weak self] in self?.clipboardWatcher.skipCurrentContents() }

        configureScreenshotWatcher()
        configureClipboardWatcher()
        configureNotifications()
        observeSettings()
        registerHotKey()

        Task {
            core.blobs.clearExports()
            await core.refreshUnviewedCount()
            await core.runCleanup()
            await core.resumePendingOCR()
        }

        if !settings.hasLaunchedBefore {
            settings.hasLaunchedBefore = true
            // Show the panel once, so a first launch is not silent.
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { [weak self] in
                self?.panelController.show()
            }
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        HotKeyCenter.shared.unregister()
        screenshotWatcher.stop()
        clipboardWatcher.stop()
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        panelController?.show()
        return false
    }

    // MARK: - Screenshots

    private func configureScreenshotWatcher() {
        screenshotWatcher.onScan = { [weak self] scan in
            Task { @MainActor in
                await self?.core.handleScreenshotScan(scan)
            }
        }
        screenshotWatcher.onReadabilityChange = { [weak self] folder, readable in
            Task { @MainActor in
                guard let self, self.status.screenshotFolder == folder else { return }
                if self.status.isScreenshotFolderReadable != readable {
                    self.status.isScreenshotFolderReadable = readable
                }
            }
        }
        restartScreenshotWatcher()
    }

    private func restartScreenshotWatcher() {
        let folder = settings.screenshotFolder
        status.screenshotFolder = folder
        screenshotWatcher.start(folder: folder)
    }

    // MARK: - Clipboard

    private func configureClipboardWatcher() {
        clipboardWatcher.ignoredBundleIDs = { [weak self] in
            self?.settings.ignoredBundleIDs ?? []
        }
        clipboardWatcher.onCapture = { [weak self] snapshot in
            Task { @MainActor in
                await self?.core.ingestClipboard(snapshot)
            }
        }
        clipboardWatcher.onHousekeeping = { [weak self] in
            Task { @MainActor in
                await self?.core.runCleanup()
            }
        }
        if !settings.isCapturePaused {
            clipboardWatcher.start()
        }
    }

    // MARK: - Notifications

    private func configureNotifications() {
        notifier.onOpen = { [weak self] in self?.panelController.show() }
        core.onNewScreenshot = { [weak self] item in
            guard let self, self.settings.notifyOnScreenshot, !self.panelController.isVisible else { return }
            self.notifier.notify(about: item)
        }
        if settings.notifyOnScreenshot {
            notifier.requestAuthorization()
        }
    }

    // MARK: - Settings

    private func observeSettings() {
        settings.$hotKey.dropFirst().removeDuplicates()
            .sink { [weak self] _ in
                DispatchQueue.main.async { self?.registerHotKey() }
            }
            .store(in: &cancellables)

        settings.$screenshotFolderOverride.dropFirst().removeDuplicates()
            .sink { [weak self] _ in
                DispatchQueue.main.async { self?.restartScreenshotWatcher() }
            }
            .store(in: &cancellables)

        settings.$isCapturePaused.dropFirst().removeDuplicates()
            .sink { [weak self] paused in
                if paused {
                    self?.clipboardWatcher.stop()
                } else {
                    self?.clipboardWatcher.start()
                }
            }
            .store(in: &cancellables)

        settings.$buddyKind.dropFirst().removeDuplicates()
            .sink { [weak self] kind in
                Theme.buddy = kind
                self?.panelController.model.buddyKind = kind
            }
            .store(in: &cancellables)

        settings.$appearance.dropFirst().removeDuplicates()
            .sink { mode in
                NSApp.appearance = mode.appearance
            }
            .store(in: &cancellables)

        settings.$notifyOnScreenshot.dropFirst().removeDuplicates()
            .sink { [weak self] enabled in
                if enabled { self?.notifier.requestAuthorization() }
            }
            .store(in: &cancellables)

        // Apply new limits shortly after the user stops changing them.
        Publishers.Merge3(
            settings.$historyLimit.dropFirst().map { _ in () },
            settings.$clipboardExpiryDays.dropFirst().map { _ in () },
            settings.$screenshotExpiryDays.dropFirst().map { _ in () })
            .debounce(for: .seconds(1), scheduler: DispatchQueue.main)
            .sink { [weak self] in
                Task { @MainActor in await self?.core.runCleanup() }
            }
            .store(in: &cancellables)
    }

    // MARK: - Hotkey

    private func registerHotKey() {
        let registered = HotKeyCenter.shared.register(settings.hotKey) { [weak self] in
            self?.panelController.toggle()
        }
        status.hotKeyRegistrationFailed = !registered
    }

    /// The hotkey is released while Preferences records a new one, so it can be typed.
    private func setHotKeySuspended(_ suspended: Bool) {
        if suspended {
            HotKeyCenter.shared.unregister()
        } else {
            registerHotKey()
        }
    }

    // MARK: - Windows

    private func showPreferences() {
        panelController.hide()
        preferencesController.show()
    }

    private func presentFatalError(_ error: Error) {
        NSApp.activate(ignoringOtherApps: true)
        let alert = NSAlert()
        alert.alertStyle = .critical
        alert.messageText = L("Dropbite could not open its database")
        alert.informativeText = L(
            "The data folder at %@ could not be opened: %@",
            AppPaths.standard().supportDirectory.path, String(describing: error))
        alert.addButton(withTitle: L("Quit"))
        alert.runModal()
        NSApp.terminate(nil)
    }
}

/// The app has no visible menu bar of its own, but a main menu is still needed so
/// that ⌘X, ⌘C, ⌘V, ⌘A and ⌘Z work in text fields.
enum MainMenu {
    @MainActor
    static func make() -> NSMenu {
        let mainMenu = NSMenu()

        let appItem = NSMenuItem()
        let appMenu = NSMenu()
        appMenu.addItem(
            withTitle: L("About Dropbite"),
            action: #selector(NSApplication.orderFrontStandardAboutPanel(_:)), keyEquivalent: "")
        appItem.submenu = appMenu
        mainMenu.addItem(appItem)

        let editItem = NSMenuItem()
        let editMenu = NSMenu(title: L("Edit"))
        editMenu.addItem(withTitle: L("Undo"), action: Selector(("undo:")), keyEquivalent: "z")
        let redo = editMenu.addItem(withTitle: L("Redo"), action: Selector(("redo:")), keyEquivalent: "z")
        redo.keyEquivalentModifierMask = [.command, .shift]
        editMenu.addItem(.separator())
        editMenu.addItem(withTitle: L("Cut"), action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        editMenu.addItem(withTitle: L("Copy"), action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        editMenu.addItem(withTitle: L("Paste"), action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        editMenu.addItem(withTitle: L("Select All"), action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        editItem.submenu = editMenu
        mainMenu.addItem(editItem)

        let windowItem = NSMenuItem()
        let windowMenu = NSMenu(title: L("Window"))
        windowMenu.addItem(withTitle: L("Close"), action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
        windowItem.submenu = windowMenu
        mainMenu.addItem(windowItem)

        return mainMenu
    }
}
