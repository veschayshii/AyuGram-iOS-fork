//
//  AyuHistoryStore.swift
//  AyuGramCore
//
//  Ported from AyuGram4A (Android):
//  database/AyuDatabase.java, dao/DeletedMessageDao.java, dao/EditedMessageDao.java
//  and AyuGramDesktop Telegram/SourceFiles/ayu/data/ayu_database.cpp
//
//  This is the source code of AyuGram for iOS.
//  We do not and cannot prevent the use of our code,
//  but be respectful and credit the original author.
//
//  Copyright @Radolyn, 2023-2026
//

import Foundation
#if canImport(SQLite3)
import SQLite3
#else
import CSQLite
#endif

private let SQLITE_TRANSIENT = unsafeBitCast(-1, to: sqlite3_destructor_type.self)

public enum AyuHistoryStoreError: Error, LocalizedError {
    case openFailed(String)
    case prepareFailed(String)
    case stepFailed(String)
    case bindFailed(String)

    public var errorDescription: String? {
        switch self {
        case .openFailed(let message): return "AyuHistoryStore: open failed: \(message)"
        case .prepareFailed(let message): return "AyuHistoryStore: prepare failed: \(message)"
        case .stepFailed(let message): return "AyuHistoryStore: step failed: \(message)"
        case .bindFailed(let message): return "AyuHistoryStore: bind failed: \(message)"
        }
    }
}

/// Persistent storage for locally saved deleted messages and edit history.
///
/// SQLite schema and queries mirror `ayu-data` from AyuGram4A / AyuGramDesktop:
/// - `DeletedMessage` keeps one row per deleted message (deduplicated by
///   `userId + dialogId + topicId + messageId`).
/// - `EditedMessage` keeps every revision ordered by `entityCreateDate`.
public final class AyuHistoryStore {
    public enum Table {
        case deleted
        case edited

        var name: String {
            switch self {
            case .deleted: return "DeletedMessage"
            case .edited: return "EditedMessage"
            }
        }
    }

    private var db: OpaquePointer?
    private let lock = NSRecursiveLock()

    /// Columns of `AyuMessageRecord` in binding order (without `fakeId`).
    private static let insertColumns: [String] = [
        "userId", "dialogId", "groupedId", "peerId", "fromId", "topicId",
        "messageId", "date", "flags", "editDate", "views",
        "fwdFlags", "fwdFromId", "fwdName", "fwdDate", "fwdPostAuthor",
        "replyFlags", "replyMessageId", "replyPeerId", "replyTopId", "replyForumTopic",
        "entityCreateDate", "text", "textEntities", "mediaPath", "hqThumbPath",
        "documentType", "documentSerialized", "thumbsSerialized",
        "documentAttributesSerialized", "mimeType"
    ]

    // MARK: - Lifecycle

    /// Opens (or creates) the database at `path`.
    /// Pass `":memory:"` for an ephemeral in-memory database.
    public init(path: String) throws {
        lock.name = "com.radolyn.ayugram.historystore"

        var handle: OpaquePointer?
        let flags = SQLITE_OPEN_READWRITE | SQLITE_OPEN_CREATE | SQLITE_OPEN_FULLMUTEX
        let code = path.withCString { sqlite3_open_v2($0, &handle, flags, nil) }
        guard code == SQLITE_OK, let handle else {
            let message = handle.flatMap { String(cString: sqlite3_errmsg($0)) } ?? "code \(code)"
            if let handle { sqlite3_close_v2(handle) }
            throw AyuHistoryStoreError.openFailed(message)
        }
        db = handle

        do {
            try migrate()
        } catch {
            sqlite3_close_v2(handle)
            db = nil
            throw error
        }
    }

    /// Ephemeral in-memory store (handy for tests and previews).
    public convenience init(inMemory: Bool = true) throws {
        try self.init(path: inMemory ? ":memory:" : AyuHistoryStore.defaultDatabasePath())
    }

    deinit {
        lock.lock()
        if let db {
            sqlite3_close_v2(db)
        }
        db = nil
        lock.unlock()
    }

    /// Default database location: `<Application Support>/ayu-data/ayudata.db`.
    public static func defaultDatabasePath() -> String {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSTemporaryDirectory())
        return base
            .appendingPathComponent("ayu-data")
            .appendingPathComponent("ayudata.db")
            .path
    }

    // MARK: - Schema

    private func migrate() throws {
        try execute("PRAGMA journal_mode = WAL;")
        try execute("PRAGMA synchronous = NORMAL;")
        try execute("PRAGMA foreign_keys = ON;")

        for table in [Table.deleted, Table.edited] {
            try execute(AyuHistoryStore.createTableSQL(table))
        }

        try execute("""
        CREATE INDEX IF NOT EXISTS idx_deleted_message_userId_dialogId_topicId_messageId
        ON DeletedMessage (userId, dialogId, topicId, messageId);
        """)
        try execute("""
        CREATE INDEX IF NOT EXISTS idx_deleted_message_userId_dialogId_groupedId
        ON DeletedMessage (userId, dialogId, groupedId);
        """)
        try execute("""
        CREATE INDEX IF NOT EXISTS idx_edited_message_userId_dialogId_messageId
        ON EditedMessage (userId, dialogId, messageId);
        """)
    }

    private static func createTableSQL(_ table: Table) -> String {
        """
        CREATE TABLE IF NOT EXISTS \(table.name) (
            fakeId INTEGER PRIMARY KEY AUTOINCREMENT,
            userId INTEGER NOT NULL,
            dialogId INTEGER NOT NULL,
            groupedId INTEGER NOT NULL DEFAULT 0,
            peerId INTEGER NOT NULL DEFAULT 0,
            fromId INTEGER NOT NULL DEFAULT 0,
            topicId INTEGER NOT NULL DEFAULT 0,
            messageId INTEGER NOT NULL,
            date INTEGER NOT NULL DEFAULT 0,
            flags INTEGER NOT NULL DEFAULT 0,
            editDate INTEGER NOT NULL DEFAULT 0,
            views INTEGER NOT NULL DEFAULT 0,
            fwdFlags INTEGER NOT NULL DEFAULT 0,
            fwdFromId INTEGER NOT NULL DEFAULT 0,
            fwdName TEXT,
            fwdDate INTEGER NOT NULL DEFAULT 0,
            fwdPostAuthor TEXT,
            replyFlags INTEGER NOT NULL DEFAULT 0,
            replyMessageId INTEGER NOT NULL DEFAULT 0,
            replyPeerId INTEGER NOT NULL DEFAULT 0,
            replyTopId INTEGER NOT NULL DEFAULT 0,
            replyForumTopic INTEGER NOT NULL DEFAULT 0,
            entityCreateDate INTEGER NOT NULL DEFAULT 0,
            text TEXT,
            textEntities BLOB,
            mediaPath TEXT,
            hqThumbPath TEXT,
            documentType INTEGER NOT NULL DEFAULT 0,
            documentSerialized BLOB,
            thumbsSerialized BLOB,
            documentAttributesSerialized BLOB,
            mimeType TEXT
        );
        """
    }

    // MARK: - Deleted messages

    /// Inserts a deleted message unless the same message is already stored.
    /// Returns the `fakeId` of the new or existing row.
    @discardableResult
    public func insertDeleted(_ message: AyuMessageRecord) throws -> Int64 {
        lock.lock()
        defer { lock.unlock() }

        if let existing = try existingDeletedId(
            userId: message.userId,
            dialogId: message.dialogId,
            topicId: message.topicId,
            messageId: message.messageId
        ) {
            return existing
        }
        return try insert(into: .deleted, record: message)
    }

    public func existsDeletedMessage(
        userId: Int64,
        dialogId: Int64,
        topicId: Int64 = 0,
        messageId: Int32
    ) throws -> Bool {
        lock.lock()
        defer { lock.unlock() }
        return try existingDeletedId(
            userId: userId,
            dialogId: dialogId,
            topicId: topicId,
            messageId: messageId
        ) != nil
    }

    public func getDeletedMessage(
        userId: Int64,
        dialogId: Int64,
        messageId: Int32
    ) throws -> AyuMessageRecord? {
        lock.lock()
        defer { lock.unlock() }
        let sql = """
        SELECT * FROM DeletedMessage
        WHERE userId = ? AND dialogId = ? AND messageId = ?
        ORDER BY fakeId DESC LIMIT 1;
        """
        return try queryOne(sql, args: [.int64(userId), .int64(dialogId), .int32(messageId)])
    }

    public func getDeletedMessages(
        userId: Int64,
        dialogId: Int64,
        topicId: Int64,
        startId: Int32,
        endId: Int32,
        limit: Int = 100
    ) throws -> [AyuMessageRecord] {
        lock.lock()
        defer { lock.unlock() }
        let sql = """
        SELECT * FROM DeletedMessage
        WHERE userId = ? AND dialogId = ? AND topicId = ? AND messageId >= ? AND messageId <= ?
        ORDER BY messageId LIMIT ?;
        """
        return try queryMany(sql, args: [
            .int64(userId), .int64(dialogId), .int64(topicId),
            .int32(startId), .int32(endId), .int32(Int32(clamping: limit))
        ])
    }

    public func getDeletedMessagesGrouped(
        userId: Int64,
        dialogId: Int64,
        groupedId: Int64
    ) throws -> [AyuMessageRecord] {
        lock.lock()
        defer { lock.unlock() }
        let sql = """
        SELECT * FROM DeletedMessage
        WHERE userId = ? AND dialogId = ? AND groupedId = ?
        ORDER BY messageId;
        """
        return try queryMany(sql, args: [.int64(userId), .int64(dialogId), .int64(groupedId)])
    }

    public func deleteDeletedMessage(
        userId: Int64,
        dialogId: Int64,
        messageId: Int32
    ) throws {
        lock.lock()
        defer { lock.unlock() }
        try execute(
            "DELETE FROM DeletedMessage WHERE userId = ? AND dialogId = ? AND messageId = ?;",
            args: [.int64(userId), .int64(dialogId), .int32(messageId)]
        )
    }

    // MARK: - Edited messages (revisions)

    /// Inserts a new edit revision. Every revision is kept.
    @discardableResult
    public func insertEdited(_ message: AyuMessageRecord) throws -> Int64 {
        lock.lock()
        defer { lock.unlock() }
        return try insert(into: .edited, record: message)
    }

    /// All revisions of a message, oldest first.
    public func editedRevisions(
        userId: Int64,
        dialogId: Int64,
        messageId: Int32
    ) throws -> [AyuMessageRecord] {
        lock.lock()
        defer { lock.unlock() }
        let sql = """
        SELECT * FROM EditedMessage
        WHERE userId = ? AND dialogId = ? AND messageId = ?
        ORDER BY entityCreateDate ASC, fakeId ASC;
        """
        return try queryMany(sql, args: [.int64(userId), .int64(dialogId), .int32(messageId)])
    }

    /// Most recent revision of a message.
    public func latestEditedRevision(
        userId: Int64,
        dialogId: Int64,
        messageId: Int32
    ) throws -> AyuMessageRecord? {
        lock.lock()
        defer { lock.unlock() }
        let sql = """
        SELECT * FROM EditedMessage
        WHERE userId = ? AND dialogId = ? AND messageId = ?
        ORDER BY entityCreateDate DESC, fakeId DESC LIMIT 1;
        """
        return try queryOne(sql, args: [.int64(userId), .int64(dialogId), .int32(messageId)])
    }

    public func hasEditedRevisions(
        userId: Int64,
        dialogId: Int64,
        messageId: Int32
    ) throws -> Bool {
        lock.lock()
        defer { lock.unlock() }
        let sql = """
        SELECT EXISTS(
            SELECT 1 FROM EditedMessage
            WHERE userId = ? AND dialogId = ? AND messageId = ?
        );
        """
        return try scalarInt(sql, args: [.int64(userId), .int64(dialogId), .int32(messageId)]) != 0
    }

    /// Updates the media path for revisions that referenced `oldPath`
    /// (mirrors `EditedMessageDao.updateAttachmentForRevisionsBetweenDates`).
    public func updateEditedAttachmentPath(
        userId: Int64,
        dialogId: Int64,
        messageId: Int32,
        oldPath: String?,
        newPath: String?
    ) throws {
        lock.lock()
        defer { lock.unlock() }
        let sql = """
        UPDATE EditedMessage SET mediaPath = ?
        WHERE userId = ? AND dialogId = ? AND messageId = ? AND mediaPath IS ?;
        """
        try execute(sql, args: [
            .text(newPath), .int64(userId), .int64(dialogId), .int32(messageId), .text(oldPath)
        ])
    }

    // MARK: - Maintenance

    /// Removes all history for one account (all dialogs).
    public func clearHistory(userId: Int64) throws {
        lock.lock()
        defer { lock.unlock() }
        try execute("DELETE FROM DeletedMessage WHERE userId = ?;", args: [.int64(userId)])
        try execute("DELETE FROM EditedMessage WHERE userId = ?;", args: [.int64(userId)])
    }

    /// Removes all history for one dialog of one account.
    public func clearHistory(userId: Int64, dialogId: Int64) throws {
        lock.lock()
        defer { lock.unlock() }
        try execute(
            "DELETE FROM DeletedMessage WHERE userId = ? AND dialogId = ?;",
            args: [.int64(userId), .int64(dialogId)]
        )
        try execute(
            "DELETE FROM EditedMessage WHERE userId = ? AND dialogId = ?;",
            args: [.int64(userId), .int64(dialogId)]
        )
    }

    /// Total number of rows across both tables (diagnostics / tests).
    public func totalRecordCount() throws -> Int {
        lock.lock()
        defer { lock.unlock() }
        let deleted = try scalarInt("SELECT COUNT(*) FROM DeletedMessage;", args: [])
        let edited = try scalarInt("SELECT COUNT(*) FROM EditedMessage;", args: [])
        return Int(deleted + edited)
    }

    // MARK: - SQLite helpers

    private enum Arg {
        case int64(Int64)
        case int32(Int32)
        case text(String?)
    }

    private func existingDeletedId(
        userId: Int64,
        dialogId: Int64,
        topicId: Int64,
        messageId: Int32
    ) throws -> Int64? {
        let sql = """
        SELECT fakeId FROM DeletedMessage
        WHERE userId = ? AND dialogId = ? AND topicId = ? AND messageId = ?
        LIMIT 1;
        """
        let args: [Arg] = [.int64(userId), .int64(dialogId), .int64(topicId), .int32(messageId)]
        guard let stmt = try prepare(sql) else { return nil }
        defer { sqlite3_finalize(stmt) }
        try bind(args, to: stmt)
        let code = sqlite3_step(stmt)
        if code == SQLITE_ROW {
            return sqlite3_column_int64(stmt, 0)
        }
        if code == SQLITE_DONE {
            return nil
        }
        throw AyuHistoryStoreError.stepFailed(String(cString: sqlite3_errmsg(requireDB())))
    }

    private func insert(into table: Table, record: AyuMessageRecord) throws -> Int64 {
        let db = try requireDB()
        let columns = AyuHistoryStore.insertColumns.joined(separator: ", ")
        let placeholders = Array(repeating: "?", count: AyuHistoryStore.insertColumns.count).joined(separator: ", ")
        let sql = "INSERT INTO \(table.name) (\(columns)) VALUES (\(placeholders));"

        let stmt = try prepare(sql)
        defer { sqlite3_finalize(stmt) }

        var index: Int32 = 1
        func bindInt64(_ value: Int64) throws {
            guard sqlite3_bind_int64(stmt, index, value) == SQLITE_OK else {
                throw AyuHistoryStoreError.bindFailed(String(cString: sqlite3_errmsg(db)))
            }
            index += 1
        }
        func bindInt32(_ value: Int32) throws {
            guard sqlite3_bind_int(stmt, index, value) == SQLITE_OK else {
                throw AyuHistoryStoreError.bindFailed(String(cString: sqlite3_errmsg(db)))
            }
            index += 1
        }
        func bindText(_ value: String?) throws {
            let code: Int32
            if let value {
                code = sqlite3_bind_text(stmt, index, value, -1, SQLITE_TRANSIENT)
            } else {
                code = sqlite3_bind_null(stmt, index)
            }
            guard code == SQLITE_OK else {
                throw AyuHistoryStoreError.bindFailed(String(cString: sqlite3_errmsg(db)))
            }
            index += 1
        }
        func bindBlob(_ value: Data?) throws {
            let code: Int32
            if let value {
                if value.isEmpty {
                    code = sqlite3_bind_zeroblob(stmt, index, 0)
                } else {
                    code = value.withUnsafeBytes { raw -> Int32 in
                        sqlite3_bind_blob(stmt, index, raw.baseAddress, Int32(raw.count), SQLITE_TRANSIENT)
                    }
                }
            } else {
                code = sqlite3_bind_null(stmt, index)
            }
            guard code == SQLITE_OK else {
                throw AyuHistoryStoreError.bindFailed(String(cString: sqlite3_errmsg(db)))
            }
            index += 1
        }

        try bindInt64(record.userId)
        try bindInt64(record.dialogId)
        try bindInt64(record.groupedId)
        try bindInt64(record.peerId)
        try bindInt64(record.fromId)
        try bindInt64(record.topicId)
        try bindInt32(record.messageId)
        try bindInt32(record.date)
        try bindInt32(record.flags)
        try bindInt32(record.editDate)
        try bindInt32(record.views)
        try bindInt32(record.fwdFlags)
        try bindInt64(record.fwdFromId)
        try bindText(record.fwdName)
        try bindInt32(record.fwdDate)
        try bindText(record.fwdPostAuthor)
        try bindInt32(record.replyFlags)
        try bindInt32(record.replyMessageId)
        try bindInt64(record.replyPeerId)
        try bindInt32(record.replyTopId)
        try bindInt32(record.replyForumTopic ? 1 : 0)
        try bindInt64(record.entityCreateDate)
        try bindText(record.text)
        try bindBlob(record.textEntities)
        try bindText(record.mediaPath)
        try bindText(record.hqThumbPath)
        try bindInt32(record.documentType)
        try bindBlob(record.documentSerialized)
        try bindBlob(record.thumbsSerialized)
        try bindBlob(record.documentAttributesSerialized)
        try bindText(record.mimeType)

        let code = sqlite3_step(stmt)
        guard code == SQLITE_DONE else {
            throw AyuHistoryStoreError.stepFailed(String(cString: sqlite3_errmsg(db)))
        }
        return sqlite3_last_insert_rowid(db)
    }

    private func bind(_ args: [Arg], to stmt: OpaquePointer) throws {
        let db = try requireDB()
        for (offset, arg) in args.enumerated() {
            let index = Int32(offset + 1)
            let code: Int32
            switch arg {
            case .int64(let value):
                code = sqlite3_bind_int64(stmt, index, value)
            case .int32(let value):
                code = sqlite3_bind_int(stmt, index, value)
            case .text(let value):
                if let value {
                    code = sqlite3_bind_text(stmt, index, value, -1, SQLITE_TRANSIENT)
                } else {
                    code = sqlite3_bind_null(stmt, index)
                }
            }
            guard code == SQLITE_OK else {
                throw AyuHistoryStoreError.bindFailed(String(cString: sqlite3_errmsg(db)))
            }
        }
    }

    private func queryOne(_ sql: String, args: [Arg]) throws -> AyuMessageRecord? {
        let rows = try queryMany(sql, args: args)
        return rows.first
    }

    private func queryMany(_ sql: String, args: [Arg]) throws -> [AyuMessageRecord] {
        let db = try requireDB()
        let stmt = try prepare(sql)
        defer { sqlite3_finalize(stmt) }
        try bind(args, to: stmt)

        var result: [AyuMessageRecord] = []
        while true {
            let code = sqlite3_step(stmt)
            if code == SQLITE_ROW {
                result.append(readRecord(stmt))
            } else if code == SQLITE_DONE {
                break
            } else {
                throw AyuHistoryStoreError.stepFailed(String(cString: sqlite3_errmsg(db)))
            }
        }
        return result
    }

    private func scalarInt(_ sql: String, args: [Arg]) throws -> Int64 {
        let db = try requireDB()
        let stmt = try prepare(sql)
        defer { sqlite3_finalize(stmt) }
        try bind(args, to: stmt)
        let code = sqlite3_step(stmt)
        if code == SQLITE_ROW {
            return sqlite3_column_int64(stmt, 0)
        }
        if code == SQLITE_DONE {
            return 0
        }
        throw AyuHistoryStoreError.stepFailed(String(cString: sqlite3_errmsg(db)))
    }

    private func execute(_ sql: String, args: [Arg] = []) throws {
        let db = try requireDB()
        if args.isEmpty {
            var errorMessage: UnsafeMutablePointer<CChar>?
            let code = sqlite3_exec(db, sql, nil, nil, &errorMessage)
            if code != SQLITE_OK {
                let message = errorMessage.map { String(cString: $0) } ?? String(cString: sqlite3_errmsg(db))
                if let errorMessage { sqlite3_free(errorMessage) }
                throw AyuHistoryStoreError.stepFailed(message)
            }
            return
        }
        let stmt = try prepare(sql)
        defer { sqlite3_finalize(stmt) }
        try bind(args, to: stmt)
        let code = sqlite3_step(stmt)
        guard code == SQLITE_DONE else {
            throw AyuHistoryStoreError.stepFailed(String(cString: sqlite3_errmsg(db)))
        }
    }

    private func requireDB() throws -> OpaquePointer {
        guard let db else {
            throw AyuHistoryStoreError.openFailed("database is closed")
        }
        return db
    }

    private func prepare(_ sql: String) throws -> OpaquePointer {
        let db = try requireDB()
        var stmt: OpaquePointer?
        let code = sqlite3_prepare_v2(db, sql, -1, &stmt, nil)
        guard code == SQLITE_OK, let stmt else {
            throw AyuHistoryStoreError.prepareFailed(String(cString: sqlite3_errmsg(db)))
        }
        return stmt
    }

    // MARK: - Row decoding

    private func readRecord(_ stmt: OpaquePointer) -> AyuMessageRecord {
        AyuMessageRecord(
            fakeId: columnInt64(stmt, 0),
            userId: columnInt64(stmt, 1),
            dialogId: columnInt64(stmt, 2),
            groupedId: columnInt64(stmt, 3),
            peerId: columnInt64(stmt, 4),
            fromId: columnInt64(stmt, 5),
            topicId: columnInt64(stmt, 6),
            messageId: columnInt32(stmt, 7),
            date: columnInt32(stmt, 8),
            flags: columnInt32(stmt, 9),
            editDate: columnInt32(stmt, 10),
            views: columnInt32(stmt, 11),
            fwdFlags: columnInt32(stmt, 12),
            fwdFromId: columnInt64(stmt, 13),
            fwdName: columnString(stmt, 14),
            fwdDate: columnInt32(stmt, 15),
            fwdPostAuthor: columnString(stmt, 16),
            replyFlags: columnInt32(stmt, 17),
            replyMessageId: columnInt32(stmt, 18),
            replyPeerId: columnInt64(stmt, 19),
            replyTopId: columnInt32(stmt, 20),
            replyForumTopic: columnInt64(stmt, 21) != 0,
            entityCreateDate: columnInt64(stmt, 22),
            text: columnString(stmt, 23),
            textEntities: columnBlob(stmt, 24),
            mediaPath: columnString(stmt, 25),
            hqThumbPath: columnString(stmt, 26),
            documentType: columnInt32(stmt, 27),
            documentSerialized: columnBlob(stmt, 28),
            thumbsSerialized: columnBlob(stmt, 29),
            documentAttributesSerialized: columnBlob(stmt, 30),
            mimeType: columnString(stmt, 31)
        )
    }

    private func columnInt64(_ stmt: OpaquePointer, _ index: Int32) -> Int64 {
        sqlite3_column_int64(stmt, index)
    }

    private func columnInt32(_ stmt: OpaquePointer, _ index: Int32) -> Int32 {
        Int32(sqlite3_column_int64(stmt, index))
    }

    private func columnString(_ stmt: OpaquePointer, _ index: Int32) -> String? {
        guard sqlite3_column_type(stmt, index) != SQLITE_NULL,
              let pointer = sqlite3_column_text(stmt, index) else {
            return nil
        }
        return String(cString: pointer)
    }

    private func columnBlob(_ stmt: OpaquePointer, _ index: Int32) -> Data? {
        guard sqlite3_column_type(stmt, index) != SQLITE_NULL else {
            return nil
        }
        let count = Int(sqlite3_column_bytes(stmt, index))
        guard count > 0, let pointer = sqlite3_column_blob(stmt, index) else {
            return Data()
        }
        return Data(bytes: pointer, count: count)
    }
}
