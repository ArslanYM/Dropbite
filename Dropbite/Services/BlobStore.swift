import Foundation

/// Stores clipboard images and "Keep a copy" files, named by their content hash.
///
/// Blobs live in `~/Library/Application Support/Dropbite/blobs/`. When a blob has to
/// leave Dropbite under a readable name (drag out, copy), it is cloned into the cache
/// export folder first.
final class BlobStore: @unchecked Sendable {
    let directory: URL
    let exportDirectory: URL

    init(directory: URL, exportDirectory: URL) {
        self.directory = directory
        self.exportDirectory = exportDirectory
    }

    func url(hash: String, ext: String?) -> URL {
        if let ext, !ext.isEmpty {
            return directory.appendingPathComponent("\(hash).\(ext)")
        }
        return directory.appendingPathComponent(hash)
    }

    func exists(hash: String, ext: String?) -> Bool {
        FileManager.default.fileExists(atPath: url(hash: hash, ext: ext).path)
    }

    /// Writes `data` and returns its content hash. Storing the same data twice is a no-op.
    @discardableResult
    func store(data: Data, ext: String) throws -> String {
        let hash = Hashing.sha256(data)
        let destination = url(hash: hash, ext: ext)
        if !FileManager.default.fileExists(atPath: destination.path) {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            try data.write(to: destination, options: .atomic)
        }
        return hash
    }

    /// Copies a file or folder into the store. Files are named by the hash of their
    /// content; folders by the hash of their path, because hashing a tree is too slow.
    func storeCopy(of source: URL) throws -> (hash: String, ext: String) {
        let fileManager = FileManager.default
        var isDirectory: ObjCBool = false
        guard fileManager.fileExists(atPath: source.path, isDirectory: &isDirectory) else {
            throw CocoaError(.fileNoSuchFile)
        }
        let ext = source.pathExtension.lowercased()
        let hash = isDirectory.boolValue
            ? Hashing.sha256("directory:" + source.path)
            : try Hashing.sha256(fileAt: source)
        let destination = url(hash: hash, ext: ext)
        if !fileManager.fileExists(atPath: destination.path) {
            try fileManager.createDirectory(at: directory, withIntermediateDirectories: true)
            try fileManager.copyItem(at: source, to: destination)
        }
        return (hash, ext)
    }

    func remove(hash: String, ext: String?) {
        let fileManager = FileManager.default
        try? fileManager.removeItem(at: url(hash: hash, ext: ext))
        try? fileManager.removeItem(at: exportDirectory.appendingPathComponent(hash, isDirectory: true))
    }

    /// Returns a copy of the blob under `preferredName`, so that it can be dragged or
    /// pasted with a readable filename. On APFS the copy is a clone and takes no space.
    func exportURL(hash: String, ext: String?, preferredName: String) -> URL? {
        let fileManager = FileManager.default
        let source = url(hash: hash, ext: ext)
        guard fileManager.fileExists(atPath: source.path) else { return nil }
        let folder = exportDirectory.appendingPathComponent(hash, isDirectory: true)
        let destination = folder.appendingPathComponent(Self.sanitizedFilename(preferredName))
        if fileManager.fileExists(atPath: destination.path) { return destination }
        do {
            try fileManager.createDirectory(at: folder, withIntermediateDirectories: true)
            try fileManager.copyItem(at: source, to: destination)
            return destination
        } catch {
            return source
        }
    }

    /// Empties the export folder. Called at launch; exports are recreated on demand.
    func clearExports() {
        try? FileManager.default.removeItem(at: exportDirectory)
    }

    static func sanitizedFilename(_ name: String) -> String {
        let cleaned = name
            .replacingOccurrences(of: "/", with: "-")
            .replacingOccurrences(of: ":", with: "-")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return cleaned.isEmpty ? "Untitled" : cleaned
    }
}
