import AppKit
import QuickLookThumbnailing

/// Generates thumbnails with QuickLookThumbnailing and caches them in memory and
/// in `~/Library/Caches/Dropbite/thumbnails/`. The cache key includes the file's size
/// and modification date, so an edited file gets a fresh thumbnail.
final class ThumbnailService: @unchecked Sendable {
    private final class Entry {
        let key: String
        let image: NSImage

        init(key: String, image: NSImage) {
            self.key = key
            self.image = image
        }
    }

    private struct Located: Sendable {
        let url: URL
        let key: String
    }

    /// Carries an image out of a background task. The image is not shared until it is returned.
    private struct ImageBox: @unchecked Sendable {
        let image: NSImage?
    }

    private let directory: URL
    private let memory = NSCache<NSString, Entry>()

    init(directory: URL) {
        self.directory = directory
        memory.countLimit = 600
    }

    /// The thumbnail already in memory, if any. Safe to call from the main thread.
    func cachedImage(for candidates: [URL]) -> NSImage? {
        guard let path = candidates.first?.path else { return nil }
        return memory.object(forKey: path as NSString)?.image
    }

    /// Returns a thumbnail for the first candidate that exists on disk.
    /// All file access and decoding happens off the main thread.
    func thumbnail(for candidates: [URL]) async -> NSImage? {
        guard let memoryKey = candidates.first?.path else { return nil }

        let located = await Task.detached(priority: .utility) { () -> Located? in
            for url in candidates {
                guard let attributes = try? FileManager.default.attributesOfItem(atPath: url.path) else { continue }
                let modified = (attributes[.modificationDate] as? Date)?.timeIntervalSince1970 ?? 0
                let size = (attributes[.size] as? NSNumber)?.int64Value ?? 0
                return Located(url: url, key: Hashing.sha256("\(url.path)|\(modified)|\(size)"))
            }
            return nil
        }.value
        guard let located else { return nil }

        if let entry = memory.object(forKey: memoryKey as NSString), entry.key == located.key {
            return entry.image
        }

        let cacheURL = directory.appendingPathComponent(located.key + ".png")
        let cached = await Task.detached(priority: .utility) { () -> ImageBox in
            guard let data = try? Data(contentsOf: cacheURL) else { return ImageBox(image: nil) }
            return ImageBox(image: NSImage(data: data))
        }.value.image
        if let cached {
            memory.setObject(Entry(key: located.key, image: cached), forKey: memoryKey as NSString)
            return cached
        }

        let request = QLThumbnailGenerator.Request(
            fileAt: located.url,
            size: CGSize(width: 360, height: 240),
            scale: 2,
            representationTypes: .all)
        guard let representation = try? await QLThumbnailGenerator.shared.generateBestRepresentation(for: request) else {
            return nil
        }
        let cgImage = representation.cgImage
        let image = NSImage(cgImage: cgImage, size: NSSize(width: cgImage.width / 2, height: cgImage.height / 2))
        memory.setObject(Entry(key: located.key, image: image), forKey: memoryKey as NSString)

        let directory = self.directory
        Task.detached(priority: .background) {
            guard let data = NSBitmapImageRep(cgImage: cgImage).representation(using: .png, properties: [:]) else { return }
            try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            try? data.write(to: cacheURL, options: .atomic)
        }
        return image
    }

    /// Deletes cached thumbnails that have not been regenerated for a while.
    /// They are rebuilt on demand, so this only bounds the size of the cache.
    func prune(olderThan date: Date) {
        let fileManager = FileManager.default
        guard let files = try? fileManager.contentsOfDirectory(
            at: directory, includingPropertiesForKeys: [.contentModificationDateKey]) else { return }
        for file in files {
            let modified = (try? file.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate
            if let modified, modified < date {
                try? fileManager.removeItem(at: file)
            }
        }
    }
}
