import Foundation

/// The index of everything Dropbite knows about. All queries run on this actor,
/// so the database is never touched from the main thread.
actor ItemStore {
    /// What to do when an item with the same source and content hash already exists.
    enum ConflictPolicy: Sendable {
        /// Move the existing item to the top by giving it the new creation date.
        case bump
        /// Leave the existing item untouched.
        case ignore
    }

    struct UpsertResult: Sendable {
        let item: DropbiteItem
        let inserted: Bool
    }

    /// A file-backed item and the state needed to check whether its files still exist.
    struct FileEntry: Sendable {
        let id: Int64
        let paths: [String]
        let hasKeptCopy: Bool
        let isMissing: Bool
    }

    private static let columns = """
    items.id, items.source, items.kind, items.title, items.text, items.file_paths, items.blob_hash, \
    items.blob_ext, items.content_hash, items.ocr_text, items.source_app, items.byte_size, \
    items.pinned, items.missing, items.viewed, items.created_at
    """

    private let database: SQLiteDatabase

    /// Opens the store at `url`, or an in-memory store when `url` is nil.
    init(url: URL?) throws {
        database = try SQLiteDatabase(path: url?.path ?? ":memory:")
        try Schema.migrate(database)
    }

    // MARK: - Writing

    /// Inserts an item, or applies `policy` if the same content is already stored.
    /// Returns nil for a screenshot the user previously removed from the inbox.
    @discardableResult
    func upsert(_ new: NewItem, onConflict policy: ConflictPolicy) throws -> UpsertResult? {
        if new.source == .screenshot {
            let dismissed = try database.query(
                "SELECT 1 FROM dismissed WHERE content_hash = ?", [.text(new.contentHash)])
            if !dismissed.isEmpty { return nil }
        }

        let existing = try database.query(
            "SELECT \(Self.columns) FROM items WHERE source = ? AND content_hash = ?",
            [.text(new.source.rawValue), .text(new.contentHash)]
        ).first.map(Self.item(from:))

        if let existing {
            guard policy == .bump else { return UpsertResult(item: existing, inserted: false) }
            try database.execute(
                "UPDATE items SET created_at = ?, missing = 0 WHERE id = ?",
                [.date(new.createdAt), .integer(existing.id)])
            var bumped = existing
            bumped.createdAt = new.createdAt
            bumped.isMissing = false
            return UpsertResult(item: bumped, inserted: false)
        }

        try database.execute(
            """
            INSERT INTO items (source, kind, title, text, file_paths, blob_hash, blob_ext, content_hash,
                               ocr_text, source_app, byte_size, pinned, missing, viewed, created_at)
            VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, 0, ?, ?)
            """,
            [
                .text(new.source.rawValue),
                .text(new.kind.rawValue),
                .text(new.title),
                .optionalText(new.text),
                new.filePaths.isEmpty ? .null : .text(new.filePaths.joined(separator: "\n")),
                .optionalText(new.blobHash),
                .optionalText(new.blobExt),
                .text(new.contentHash),
                .optionalText(new.ocrText),
                .optionalText(new.sourceApp),
                .integer(new.byteSize),
                .bool(new.isPinned),
                .bool(new.isViewed),
                .date(new.createdAt),
            ])
        let id = database.lastInsertRowID
        guard let item = try item(id: id) else {
            throw SQLiteError(code: -1, message: "inserted row \(id) could not be read back")
        }
        return UpsertResult(item: item, inserted: true)
    }

    /// Deletes items and returns what was deleted, so the caller can clean up blobs.
    /// Removed screenshots are remembered so a folder rescan does not re-add them.
    @discardableResult
    func delete(ids: [Int64]) throws -> [DropbiteItem] {
        guard !ids.isEmpty else { return [] }
        let victims = try items(ids: ids)
        let now = Date()
        try database.transaction {
            for item in victims {
                if item.source == .screenshot {
                    try database.execute(
                        "INSERT OR REPLACE INTO dismissed (content_hash, dismissed_at) VALUES (?, ?)",
                        [.text(item.contentHash), .date(now)])
                }
                try database.execute("DELETE FROM items WHERE id = ?", [.integer(item.id)])
            }
        }
        return victims
    }

    func setPinned(ids: [Int64], pinned: Bool) throws {
        try database.transaction {
            for id in ids {
                try database.execute("UPDATE items SET pinned = ? WHERE id = ?", [.bool(pinned), .integer(id)])
            }
        }
    }

    func setOCRText(id: Int64, text: String) throws {
        try database.execute("UPDATE items SET ocr_text = ? WHERE id = ?", [.text(text), .integer(id)])
    }

    func setMissing(id: Int64, missing: Bool) throws {
        try database.execute("UPDATE items SET missing = ? WHERE id = ?", [.bool(missing), .integer(id)])
    }

    func setBlob(id: Int64, hash: String?, ext: String?) throws {
        try database.execute(
            "UPDATE items SET blob_hash = ?, blob_ext = ?, missing = CASE WHEN ? IS NULL THEN missing ELSE 0 END WHERE id = ?",
            [.optionalText(hash), .optionalText(ext), .optionalText(hash), .integer(id)])
    }

    func markAllScreenshotsViewed() throws {
        try database.execute("UPDATE items SET viewed = 1 WHERE viewed = 0")
    }

    // MARK: - Cleanup

    /// Deletes unpinned entries older than their lifetime. A nil lifetime means "keep forever".
    /// Screenshot files on disk are never touched; only the index entries go away.
    @discardableResult
    func deleteExpired(now: Date, clipboardLifetime: TimeInterval?, screenshotLifetime: TimeInterval?) throws -> [DropbiteItem] {
        var ids: [Int64] = []
        if let clipboardLifetime {
            let cutoff = now.addingTimeInterval(-clipboardLifetime)
            ids += try database.query(
                "SELECT id FROM items WHERE pinned = 0 AND source != 'screenshot' AND created_at < ?",
                [.date(cutoff)]).map { $0.int(0) }
        }
        if let screenshotLifetime {
            let cutoff = now.addingTimeInterval(-screenshotLifetime)
            ids += try database.query(
                "SELECT id FROM items WHERE pinned = 0 AND source = 'screenshot' AND created_at < ?",
                [.date(cutoff)]).map { $0.int(0) }
        }
        return try delete(ids: ids)
    }

    /// Keeps only the newest `limit` unpinned clipboard entries.
    @discardableResult
    func trimClipboard(limit: Int) throws -> [DropbiteItem] {
        guard limit > 0 else { return [] }
        let ids = try database.query(
            """
            SELECT id FROM items WHERE pinned = 0 AND source = 'clipboard'
            ORDER BY created_at DESC, id DESC LIMIT -1 OFFSET ?
            """,
            [.integer(Int64(limit))]).map { $0.int(0) }
        return try delete(ids: ids)
    }

    @discardableResult
    func deleteAllUnpinned() throws -> [DropbiteItem] {
        let ids = try database.query("SELECT id FROM items WHERE pinned = 0").map { $0.int(0) }
        return try delete(ids: ids)
    }

    /// Forgets removed screenshots after a while, so the table does not grow forever.
    func pruneDismissed(olderThan date: Date) throws {
        try database.execute("DELETE FROM dismissed WHERE dismissed_at < ?", [.date(date)])
    }

    // MARK: - Reading

    func item(id: Int64) throws -> DropbiteItem? {
        try database.query("SELECT \(Self.columns) FROM items WHERE id = ?", [.integer(id)])
            .first.map(Self.item(from:))
    }

    func items(ids: [Int64]) throws -> [DropbiteItem] {
        try ids.compactMap { try item(id: $0) }
    }

    /// The items of one tab, newest first.
    func items(in tab: PanelTab, limit: Int = 2_000) throws -> [DropbiteItem] {
        let filter: String
        switch tab {
        case .screenshots: filter = "source = 'screenshot'"
        case .clipboard: filter = "source != 'screenshot' AND (pinned = 0 OR source = 'clipboard')"
        case .pinned: filter = "pinned = 1"
        }
        return try database.query(
            "SELECT \(Self.columns) FROM items WHERE \(filter) ORDER BY created_at DESC, id DESC LIMIT ?",
            [.integer(Int64(limit))]).map(Self.item(from:))
    }

    func count() throws -> Int {
        Int(try database.query("SELECT COUNT(*) FROM items").first?.int(0) ?? 0)
    }

    func unviewedScreenshotCount() throws -> Int {
        Int(try database.query(
            "SELECT COUNT(*) FROM items WHERE viewed = 0 AND source = 'screenshot'").first?.int(0) ?? 0)
    }

    func unviewedScreenshotIDs() throws -> [Int64] {
        try database.query("SELECT id FROM items WHERE viewed = 0 AND source = 'screenshot'").map { $0.int(0) }
    }

    /// Screenshots that have not been through OCR yet (for example after a crash or restart).
    func screenshotsAwaitingOCR() throws -> [DropbiteItem] {
        try database.query(
            "SELECT \(Self.columns) FROM items WHERE kind = 'screenshot' AND ocr_text IS NULL AND missing = 0"
        ).map(Self.item(from:))
    }

    func fileEntries() throws -> [FileEntry] {
        try database.query(
            "SELECT id, file_paths, blob_hash, missing FROM items WHERE file_paths IS NOT NULL"
        ).map { row in
            FileEntry(
                id: row.int(0),
                paths: Self.paths(from: row.string(1)),
                hasKeptCopy: row.string(2) != nil,
                isMissing: row.bool(3))
        }
    }

    func isBlobReferenced(hash: String) throws -> Bool {
        !(try database.query("SELECT 1 FROM items WHERE blob_hash = ? LIMIT 1", [.text(hash)]).isEmpty)
    }

    // MARK: - Search

    /// Full-text search over titles, clipboard text and screenshot OCR text.
    /// Results are ranked by recency: the newest match comes first.
    func search(_ query: String, limit: Int = 300) throws -> [DropbiteItem] {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return [] }

        if let match = Self.ftsQuery(from: trimmed) {
            let rows = try database.query(
                """
                SELECT \(Self.columns) FROM items_fts
                JOIN items ON items.id = items_fts.rowid
                WHERE items_fts MATCH ?
                ORDER BY items.created_at DESC, items.id DESC LIMIT ?
                """,
                [.text(match), .integer(Int64(limit))])
            if !rows.isEmpty { return rows.map(Self.item(from:)) }
        }

        // Fallback for input the tokenizer cannot match by prefix (symbols, text without word breaks).
        let escaped = trimmed
            .replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "%", with: "\\%")
            .replacingOccurrences(of: "_", with: "\\_")
        let pattern = SQLiteValue.text("%\(escaped)%")
        return try database.query(
            """
            SELECT \(Self.columns) FROM items
            WHERE title LIKE ? ESCAPE '\\' OR text LIKE ? ESCAPE '\\' OR ocr_text LIKE ? ESCAPE '\\'
            ORDER BY created_at DESC, id DESC LIMIT ?
            """,
            [pattern, pattern, pattern, .integer(Int64(limit))]).map(Self.item(from:))
    }

    /// Turns what the user typed into an FTS5 query: every word must match as a prefix.
    /// Returns nil when the input contains nothing the tokenizer would index.
    static func ftsQuery(from input: String) -> String? {
        let tokens = input
            .split(whereSeparator: { $0.isWhitespace })
            .map { $0.replacingOccurrences(of: "\"", with: "") }
            .filter { token in token.unicodeScalars.contains { CharacterSet.alphanumerics.contains($0) } }
        guard !tokens.isEmpty else { return nil }
        return tokens.map { "\"\($0)\"*" }.joined(separator: " ")
    }

    // MARK: - Row mapping

    private static func paths(from joined: String?) -> [String] {
        guard let joined, !joined.isEmpty else { return [] }
        return joined.components(separatedBy: "\n")
    }

    private static func item(from row: SQLiteRow) -> DropbiteItem {
        DropbiteItem(
            id: row.int(0),
            source: ItemSource(rawValue: row.string(1) ?? "") ?? .clipboard,
            kind: ItemKind(rawValue: row.string(2) ?? "") ?? .text,
            title: row.string(3) ?? "",
            text: row.string(4),
            filePaths: paths(from: row.string(5)),
            blobHash: row.string(6),
            blobExt: row.string(7),
            contentHash: row.string(8) ?? "",
            ocrText: row.string(9),
            sourceApp: row.string(10),
            byteSize: row.int(11),
            isPinned: row.bool(12),
            isMissing: row.bool(13),
            isViewed: row.bool(14),
            createdAt: Date(timeIntervalSince1970: row.double(15)))
    }
}
