import Foundation

/// The database schema, applied as numbered migrations tracked in `PRAGMA user_version`.
enum Schema {
    static let migrations: [String] = [version1]

    static func migrate(_ database: SQLiteDatabase) throws {
        let current = Int(try database.query("PRAGMA user_version").first?.int(0) ?? 0)
        for (index, sql) in migrations.enumerated() where index >= current {
            try database.transaction {
                try database.executeScript(sql)
                try database.executeScript("PRAGMA user_version = \(index + 1)")
            }
        }
    }

    /// `items` holds every entry. `items_fts` is a full-text index over the title,
    /// clipboard text and OCR text, kept in step by triggers. `dismissed` remembers
    /// screenshots the user removed, so a rescan of the folder does not bring them back.
    private static let version1 = """
    CREATE TABLE items (
        id            INTEGER PRIMARY KEY AUTOINCREMENT,
        source        TEXT NOT NULL,
        kind          TEXT NOT NULL,
        title         TEXT NOT NULL DEFAULT '',
        text          TEXT,
        file_paths    TEXT,
        blob_hash     TEXT,
        blob_ext      TEXT,
        content_hash  TEXT NOT NULL,
        ocr_text      TEXT,
        source_app    TEXT,
        byte_size     INTEGER NOT NULL DEFAULT 0,
        pinned        INTEGER NOT NULL DEFAULT 0,
        missing       INTEGER NOT NULL DEFAULT 0,
        viewed        INTEGER NOT NULL DEFAULT 1,
        created_at    REAL NOT NULL
    );
    CREATE UNIQUE INDEX items_source_hash ON items(source, content_hash);
    CREATE INDEX items_source_created ON items(source, created_at DESC);
    CREATE INDEX items_pinned_created ON items(pinned, created_at DESC);
    CREATE INDEX items_blob ON items(blob_hash);

    CREATE VIRTUAL TABLE items_fts USING fts5(
        title, text, ocr_text,
        content='items', content_rowid='id',
        tokenize='unicode61 remove_diacritics 2'
    );

    CREATE TRIGGER items_after_insert AFTER INSERT ON items BEGIN
        INSERT INTO items_fts(rowid, title, text, ocr_text)
        VALUES (new.id, new.title, new.text, new.ocr_text);
    END;

    CREATE TRIGGER items_after_delete AFTER DELETE ON items BEGIN
        INSERT INTO items_fts(items_fts, rowid, title, text, ocr_text)
        VALUES ('delete', old.id, old.title, old.text, old.ocr_text);
    END;

    CREATE TRIGGER items_after_update AFTER UPDATE OF title, text, ocr_text ON items BEGIN
        INSERT INTO items_fts(items_fts, rowid, title, text, ocr_text)
        VALUES ('delete', old.id, old.title, old.text, old.ocr_text);
        INSERT INTO items_fts(rowid, title, text, ocr_text)
        VALUES (new.id, new.title, new.text, new.ocr_text);
    END;

    CREATE TABLE dismissed (
        content_hash  TEXT PRIMARY KEY,
        dismissed_at  REAL NOT NULL
    );
    """
}
