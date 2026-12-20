import SwiftUI

/// The Preferences window content.
struct PreferencesView: View {
    @ObservedObject var settings: AppSettings
    @ObservedObject var status: AppStatus
    let paths: AppPaths
    let actions: PreferencesActions

    @State private var launchAtLogin = LoginItem.isEnabled
    @State private var launchAtLoginError: String?

    private static let expiryChoices = [1, 3, 7, 14, 30, 90, 365, 0]
    private static let historyChoices = [100, 250, 500, 1_000, 2_000, 5_000]
    private static let imageSizeChoices = [5, 10, 20, 50, 100]

    var body: some View {
        TabView {
            buddy.tabItem { Label(L("Buddy"), systemImage: "face.smiling") }
            general.tabItem { Label(L("General"), systemImage: "gearshape") }
            screenshots.tabItem { Label(L("Screenshots"), systemImage: "camera.viewfinder") }
            clipboard.tabItem { Label(L("Clipboard"), systemImage: "doc.on.clipboard") }
            privacy.tabItem { Label(L("Privacy"), systemImage: "hand.raised") }
        }
        .frame(width: 560, height: 470)
    }

    // MARK: - Buddy

    private var buddy: some View {
        Form {
            Section {
                Toggle(L("Show the buddy on screen"), isOn: $settings.buddyEnabled)
            } footer: {
                FooterText(L("The buddy stays on top of your windows. Drag anything onto it to pin it, click it to open Dropbite, drag it to move it, and right-click it for the menu."))
            }

            Section {
                BuddyPicker(selection: $settings.buddyKind)
                Picker(L("Size"), selection: $settings.buddySize) {
                    ForEach(BuddySize.allCases, id: \.self) { Text($0.title).tag($0) }
                }
                .pickerStyle(.segmented)
            } header: {
                Text(L("Character"))
            } footer: {
                FooterText(L("The character opens its mouth as soon as you start dragging something anywhere on screen. With the buddy hidden, the menu bar icon and the shortcut still work."))
            }
        }
        .formStyle(.grouped)
    }

    // MARK: - General

    private var general: some View {
        Form {
            Section {
                Toggle(L("Launch Dropbite at login"), isOn: Binding(
                    get: { launchAtLogin },
                    set: { enabled in
                        launchAtLoginError = LoginItem.setEnabled(enabled)
                        launchAtLogin = LoginItem.isEnabled
                    }))
                if let launchAtLoginError {
                    WarningText(L("Launch at login could not be changed: %@", launchAtLoginError))
                }
            }

            Section {
                LabeledContent(L("Open Dropbite")) {
                    HotKeyRecorder(combo: $settings.hotKey, onRecordingChange: actions.setHotKeyRecording)
                        .frame(width: 170, height: 24)
                }
                if status.hotKeyRegistrationFailed {
                    WarningText(L("This shortcut is already used by macOS or another app. Choose a different one."))
                }
                Picker(L("Panel appears"), selection: $settings.panelPosition) {
                    ForEach(PanelPosition.allCases, id: \.self) { Text($0.title).tag($0) }
                }
                Picker(L("Appearance"), selection: $settings.appearance) {
                    ForEach(AppearanceMode.allCases, id: \.self) { Text($0.title).tag($0) }
                }
            } footer: {
                FooterText(L("Pasting with ⌘Return needs the Accessibility permission, because Dropbite sends ⌘V to the frontmost app. Copying with Return needs no permission."))
            }
        }
        .formStyle(.grouped)
    }

    // MARK: - Screenshots

    private var screenshots: some View {
        Form {
            Section {
                LabeledContent(L("Screenshot folder")) {
                    Text((status.screenshotFolder.path as NSString).abbreviatingWithTildeInPath)
                        .lineLimit(1)
                        .truncationMode(.middle)
                        .textSelection(.enabled)
                }
                if !status.isScreenshotFolderReadable {
                    VStack(alignment: .leading, spacing: 8) {
                        WarningText(L("Dropbite cannot read this folder. Allow access in System Settings → Privacy & Security → Files and Folders, or choose a different folder."))
                        HStack {
                            Button(L("Choose a Different Folder…"), action: actions.chooseScreenshotFolder)
                            Button(L("Try Again"), action: actions.retryScreenshotFolder)
                        }
                    }
                }
                HStack {
                    Button(L("Choose…"), action: actions.chooseScreenshotFolder)
                    Button(L("Use System Default")) { settings.screenshotFolderOverride = nil }
                        .disabled(settings.screenshotFolderOverride == nil)
                }
            } footer: {
                FooterText(L("By default Dropbite follows the location set in the macOS Screenshot app. Only this folder is watched, so no Screen Recording permission is needed."))
            }

            Section {
                Picker(L("Remove screenshot entries after"), selection: $settings.screenshotExpiryDays) {
                    ForEach(Self.expiryChoices, id: \.self) { Text(Self.expiryTitle($0)).tag($0) }
                }
                Toggle(L("Show a notification for new screenshots"), isOn: $settings.notifyOnScreenshot)
            } footer: {
                FooterText(L("Dropbite never moves, renames or deletes your screenshot files. Expiry only removes the entry from the inbox."))
            }
        }
        .formStyle(.grouped)
    }

    // MARK: - Clipboard

    private var clipboard: some View {
        Form {
            Section {
                Toggle(L("Pause clipboard capture"), isOn: $settings.isCapturePaused)
                Picker(L("Keep at most"), selection: $settings.historyLimit) {
                    ForEach(Self.historyChoices, id: \.self) { Text(L("%ld items", $0)).tag($0) }
                }
                Picker(L("Remove unpinned items after"), selection: $settings.clipboardExpiryDays) {
                    ForEach(Self.expiryChoices, id: \.self) { Text(Self.expiryTitle($0)).tag($0) }
                }
                Picker(L("Store full images up to"), selection: $settings.maxImageMegabytes) {
                    ForEach(Self.imageSizeChoices, id: \.self) { Text(L("%ld MB", $0)).tag($0) }
                }
            } footer: {
                FooterText(L("Larger images are kept as a reduced preview. Pinned items never expire and do not count toward the limit."))
            }

            Section {
                if settings.ignoredApps.isEmpty {
                    Text(L("No ignored apps"))
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(settings.ignoredApps) { app in
                        HStack {
                            Text(app.name)
                            Text(app.bundleID)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                                .truncationMode(.middle)
                            Spacer()
                            Button {
                                settings.ignoredApps.removeAll { $0.bundleID == app.bundleID }
                            } label: {
                                Image(systemName: "minus.circle.fill")
                                    .foregroundStyle(.secondary)
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel(L("Stop ignoring %@", app.name))
                        }
                    }
                }
                Button(L("Add App…"), action: actions.addIgnoredApp)
            } header: {
                Text(L("Ignore apps"))
            } footer: {
                FooterText(L("Anything copied while one of these apps is frontmost is never recorded. Items marked as concealed or transient, which is how password managers mark passwords, are always skipped."))
            }
        }
        .formStyle(.grouped)
    }

    // MARK: - Privacy

    private var privacy: some View {
        Form {
            Section {
                PrivacyRow(
                    symbol: "network.slash",
                    title: L("No network, ever"),
                    detail: L("Dropbite makes no network requests. There is no account, no telemetry, no update check and no license key."))
                PrivacyRow(
                    symbol: "camera.viewfinder",
                    title: L("Screenshots"),
                    detail: L("Dropbite stores the path, date and recognized text of each screenshot. The image files stay where macOS saved them and are never copied, moved or deleted."))
                PrivacyRow(
                    symbol: "doc.on.clipboard",
                    title: L("Clipboard"),
                    detail: L("Copied text, links, file paths and images are stored until they expire. Concealed and transient items, and copies from ignored apps, are never read."))
                PrivacyRow(
                    symbol: "pin",
                    title: L("Pinned items"),
                    detail: L("Dropped files are stored as links. A file is only copied into Dropbite when you choose Keep a Copy."))
            }

            Section {
                LabeledContent(L("Database and copies")) {
                    Text((paths.supportDirectory.path as NSString).abbreviatingWithTildeInPath)
                        .textSelection(.enabled)
                }
                LabeledContent(L("Thumbnail cache")) {
                    Text((paths.cachesDirectory.path as NSString).abbreviatingWithTildeInPath)
                        .textSelection(.enabled)
                }
                HStack {
                    Button(L("Open Data Folder in Finder"), action: actions.openDataFolder)
                    Button(L("Open Cache Folder"), action: actions.openCacheFolder)
                }
            } header: {
                Text(L("Where your data is stored"))
            } footer: {
                FooterText(L("To erase everything, quit Dropbite and delete these two folders."))
            }
        }
        .formStyle(.grouped)
    }

    private static func expiryTitle(_ days: Int) -> String {
        switch days {
        case 0: return L("Never")
        case 1: return L("1 day")
        case 365: return L("1 year")
        default: return L("%ld days", days)
        }
    }
}

private struct FooterText: View {
    let text: String

    init(_ text: String) {
        self.text = text
    }

    var body: some View {
        Text(text)
            .font(.caption)
            .foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct WarningText: View {
    let text: String

    init(_ text: String) {
        self.text = text
    }

    var body: some View {
        Label(text, systemImage: "exclamationmark.triangle.fill")
            .font(.callout)
            .foregroundStyle(.orange)
            .fixedSize(horizontal: false, vertical: true)
    }
}

private struct PrivacyRow: View {
    let symbol: String
    let title: String
    let detail: String

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: symbol)
                .font(.system(size: 16))
                .foregroundStyle(Color.accentColor)
                .frame(width: 24)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.headline)
                Text(detail)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.vertical, 2)
        .accessibilityElement(children: .combine)
    }
}

/// A button that records a new global hotkey when clicked.
struct HotKeyRecorder: NSViewRepresentable {
    @Binding var combo: KeyCombo
    var onRecordingChange: (Bool) -> Void

    func makeNSView(context: Context) -> HotKeyRecorderButton {
        let button = HotKeyRecorderButton()
        button.combo = combo
        button.onChange = { combo = $0 }
        button.onRecordingChange = onRecordingChange
        return button
    }

    func updateNSView(_ button: HotKeyRecorderButton, context: Context) {
        button.combo = combo
        button.onChange = { combo = $0 }
        button.onRecordingChange = onRecordingChange
    }
}

final class HotKeyRecorderButton: NSButton {
    var combo: KeyCombo = .default {
        didSet { refreshTitle() }
    }
    var onChange: ((KeyCombo) -> Void)?
    var onRecordingChange: ((Bool) -> Void)?

    private var isRecording = false {
        didSet {
            guard isRecording != oldValue else { return }
            refreshTitle()
            onRecordingChange?(isRecording)
        }
    }

    init() {
        super.init(frame: .zero)
        bezelStyle = .rounded
        setButtonType(.momentaryPushIn)
        target = self
        action = #selector(toggleRecording)
        refreshTitle()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    override var acceptsFirstResponder: Bool { true }

    private func refreshTitle() {
        title = isRecording ? L("Type a shortcut…") : combo.displayString
        setAccessibilityLabel(
            isRecording ? L("Recording a shortcut. Press Escape to cancel.") : L("Shortcut: %@. Click to change.", combo.displayString))
    }

    @objc private func toggleRecording() {
        isRecording.toggle()
        if isRecording { window?.makeFirstResponder(self) }
    }

    override func resignFirstResponder() -> Bool {
        isRecording = false
        return super.resignFirstResponder()
    }

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        guard isRecording else { return super.performKeyEquivalent(with: event) }
        record(event)
        return true
    }

    override func keyDown(with event: NSEvent) {
        guard isRecording else {
            super.keyDown(with: event)
            return
        }
        record(event)
    }

    private func record(_ event: NSEvent) {
        let escape: UInt16 = 53
        if event.keyCode == escape, event.modifierFlags.intersection(KeyCombo.supportedModifiers).isEmpty {
            isRecording = false
            return
        }
        let candidate = KeyCombo(keyCode: event.keyCode, flags: event.modifierFlags)
        guard candidate.isValid else {
            NSSound.beep()
            return
        }
        combo = candidate
        isRecording = false
        onChange?(candidate)
    }
}
