import Foundation

/// A screenshot or recording found in the watched folder.
struct ScreenshotFile: Sendable, Equatable {
    let url: URL
    let kind: ItemKind
    let createdAt: Date
    let byteSize: Int64
}

/// Finds where macOS saves screenshots.
enum ScreenshotLocation {
    /// The folder set with `defaults write com.apple.screencapture location`, or `~/Desktop`.
    static func systemDefault() -> URL {
        let value = CFPreferencesCopyAppValue("location" as CFString, "com.apple.screencapture" as CFString)
        if let raw = value as? String, !raw.isEmpty {
            return URL(fileURLWithPath: (raw as NSString).expandingTildeInPath, isDirectory: true)
        }
        return FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Desktop", isDirectory: true)
    }

    /// The folder to watch: the user's override from Preferences, or the system default.
    static func resolve(override: String?) -> URL {
        if let override, !override.isEmpty {
            return URL(fileURLWithPath: (override as NSString).expandingTildeInPath, isDirectory: true)
        }
        return systemDefault()
    }
}

/// Watches one folder for new screenshots using a `DispatchSource`.
///
/// Only the folder is observed, so no Screen Recording permission is needed, and
/// the app does no work until the folder actually changes. Files are only listed,
/// never moved, renamed or deleted.
final class ScreenshotWatcher: @unchecked Sendable {
    struct Scan: Sendable {
        let folder: URL
        let files: [ScreenshotFile]
        /// True for the first listing after `start`, false for changes seen while watching.
        let isInitial: Bool
    }

    /// Called on a background queue with the current screenshots in the folder.
    var onScan: (@Sendable (Scan) -> Void)?
    /// Called on a background queue when the folder becomes readable or unreadable.
    var onReadabilityChange: (@Sendable (URL, Bool) -> Void)?

    private let queue = DispatchQueue(label: "io.github.arslanym.dropbite.screenshot-watcher", qos: .utility)
    private var source: DispatchSourceFileSystemObject?
    private var folder: URL?
    private var pendingScan: DispatchWorkItem?
    private var hasScanned = false

    func start(folder: URL) {
        queue.async { self.startOnQueue(folder) }
    }

    func stop() {
        queue.async { self.stopOnQueue() }
    }

    private func startOnQueue(_ folder: URL) {
        stopOnQueue()
        self.folder = folder
        hasScanned = false

        let descriptor = open(folder.path, O_EVTONLY)
        guard descriptor >= 0 else {
            onReadabilityChange?(folder, false)
            return
        }
        let source = DispatchSource.makeFileSystemObjectSource(
            fileDescriptor: descriptor, eventMask: [.write, .rename, .delete], queue: queue)
        source.setEventHandler { [weak self] in self?.scheduleScan() }
        source.setCancelHandler { close(descriptor) }
        self.source = source
        source.resume()
        scan()
    }

    private func stopOnQueue() {
        pendingScan?.cancel()
        pendingScan = nil
        source?.cancel()
        source = nil
        folder = nil
    }

    /// Coalesces bursts of folder events (a screenshot is written, then renamed) into one scan.
    private func scheduleScan() {
        pendingScan?.cancel()
        let work = DispatchWorkItem { [weak self] in self?.scan() }
        pendingScan = work
        queue.asyncAfter(deadline: .now() + 0.3, execute: work)
    }

    private func scan() {
        guard let folder else { return }
        let keys: [URLResourceKey] = [.creationDateKey, .fileSizeKey, .isRegularFileKey]
        let contents: [URL]
        do {
            contents = try FileManager.default.contentsOfDirectory(
                at: folder, includingPropertiesForKeys: keys, options: [.skipsHiddenFiles])
        } catch {
            onReadabilityChange?(folder, false)
            return
        }
        onReadabilityChange?(folder, true)

        let files: [ScreenshotFile] = contents.compactMap { url in
            guard let kind = ScreenshotMatcher.classify(filename: url.lastPathComponent),
                  let values = try? url.resourceValues(forKeys: Set(keys)),
                  values.isRegularFile == true else { return nil }
            return ScreenshotFile(
                url: url,
                kind: kind,
                createdAt: values.creationDate ?? Date(),
                byteSize: Int64(values.fileSize ?? 0))
        }
        let isInitial = !hasScanned
        hasScanned = true
        onScan?(Scan(folder: folder, files: files, isInitial: isInitial))
    }
}
