import Foundation

/// Every location Dropbite writes to. Nothing is stored anywhere else.
struct AppPaths: Sendable {
    /// `~/Library/Application Support/Dropbite`: the database and blobs.
    let supportDirectory: URL
    /// `~/Library/Caches/Dropbite`: thumbnails and temporary exports, safe to delete.
    let cachesDirectory: URL

    var databaseURL: URL { supportDirectory.appendingPathComponent("dropbite.sqlite") }
    var blobsDirectory: URL { supportDirectory.appendingPathComponent("blobs", isDirectory: true) }
    var thumbnailsDirectory: URL { cachesDirectory.appendingPathComponent("thumbnails", isDirectory: true) }
    var exportDirectory: URL { cachesDirectory.appendingPathComponent("export", isDirectory: true) }

    /// The real locations. For development, setting the `DROPBITE_HOME` environment
    /// variable keeps all data under that folder instead, away from your own history.
    static func standard() -> AppPaths {
        let fileManager = FileManager.default
        if let override = ProcessInfo.processInfo.environment["DROPBITE_HOME"], !override.isEmpty {
            let root = URL(fileURLWithPath: (override as NSString).expandingTildeInPath, isDirectory: true)
            return AppPaths(
                supportDirectory: root.appendingPathComponent("Application Support/Dropbite", isDirectory: true),
                cachesDirectory: root.appendingPathComponent("Caches/Dropbite", isDirectory: true))
        }
        let home = fileManager.homeDirectoryForCurrentUser
        let support = fileManager.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? home.appendingPathComponent("Library/Application Support", isDirectory: true)
        let caches = fileManager.urls(for: .cachesDirectory, in: .userDomainMask).first
            ?? home.appendingPathComponent("Library/Caches", isDirectory: true)
        return AppPaths(
            supportDirectory: support.appendingPathComponent("Dropbite", isDirectory: true),
            cachesDirectory: caches.appendingPathComponent("Dropbite", isDirectory: true))
    }

    /// A throwaway location, used by the unit tests.
    static func temporary() -> AppPaths {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("DropbiteTests-\(UUID().uuidString)", isDirectory: true)
        return AppPaths(
            supportDirectory: root.appendingPathComponent("Support", isDirectory: true),
            cachesDirectory: root.appendingPathComponent("Caches", isDirectory: true))
    }

    func createDirectories() throws {
        let fileManager = FileManager.default
        for directory in [supportDirectory, blobsDirectory, thumbnailsDirectory, exportDirectory] {
            try fileManager.createDirectory(at: directory, withIntermediateDirectories: true)
        }
    }
}
