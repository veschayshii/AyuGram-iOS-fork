import XCTest
@testable import AyuGramCore

final class AyuHistoryStoreTests: XCTestCase {
    private var store: AyuHistoryStore!

    override func setUpWithError() throws {
        try super.setUpWithError()
        store = try AyuHistoryStore(inMemory: true)
    }

    override func tearDown() {
        store = nil
        super.tearDown()
    }

    private func sampleRecord(
        userId: Int64 = 1,
        dialogId: Int64 = 100,
        topicId: Int64 = 0,
        messageId: Int32 = 42,
        text: String? = "hello",
        entityCreateDate: Int64 = 1_000,
        groupedId: Int64 = 0
    ) -> AyuMessageRecord {
        AyuMessageRecord(
            userId: userId,
            dialogId: dialogId,
            groupedId: groupedId,
            topicId: topicId,
            messageId: messageId,
            date: 500,
            editDate: 600,
            views: 7,
            entityCreateDate: entityCreateDate,
            text: text,
            textEntities: Data([1, 2, 3]),
            mediaPath: "/tmp/photo.jpg",
            hqThumbPath: "/tmp/thumb.jpg",
            documentType: AyuConstants.DocumentType.photo.rawValue,
            documentSerialized: Data([4, 5]),
            thumbsSerialized: Data([6]),
            documentAttributesSerialized: Data([7, 8, 9]),
            mimeType: "image/jpeg"
        )
    }

    func testInsertAndReadDeletedMessageRoundTrip() throws {
        var record = sampleRecord()
        record.fakeId = 999 // must be ignored, SQLite assigns the id
        record.replyForumTopic = true
        record.fwdName = "Channel"
        record.fwdFromId = 777

        let id = try store.insertDeleted(record)
        XCTAssertNotEqual(id, 999)
        XCTAssertGreaterThan(id, 0)

        let loaded = try XCTUnwrap(store.getDeletedMessage(userId: 1, dialogId: 100, messageId: 42))
        XCTAssertEqual(loaded.fakeId, id)
        XCTAssertEqual(loaded.userId, 1)
        XCTAssertEqual(loaded.dialogId, 100)
        XCTAssertEqual(loaded.messageId, 42)
        XCTAssertEqual(loaded.text, "hello")
        XCTAssertEqual(loaded.date, 500)
        XCTAssertEqual(loaded.editDate, 600)
        XCTAssertEqual(loaded.views, 7)
        XCTAssertEqual(loaded.textEntities, Data([1, 2, 3]))
        XCTAssertEqual(loaded.mediaPath, "/tmp/photo.jpg")
        XCTAssertEqual(loaded.hqThumbPath, "/tmp/thumb.jpg")
        XCTAssertEqual(loaded.documentType, AyuConstants.DocumentType.photo.rawValue)
        XCTAssertEqual(loaded.documentSerialized, Data([4, 5]))
        XCTAssertEqual(loaded.thumbsSerialized, Data([6]))
        XCTAssertEqual(loaded.documentAttributesSerialized, Data([7, 8, 9]))
        XCTAssertEqual(loaded.mimeType, "image/jpeg")
        XCTAssertTrue(loaded.replyForumTopic)
        XCTAssertEqual(loaded.fwdName, "Channel")
        XCTAssertEqual(loaded.fwdFromId, 777)
        XCTAssertEqual(loaded.document, .photo)
    }

    func testInsertDeletedDeduplicatesByUserDialogTopicMessage() throws {
        let firstId = try store.insertDeleted(sampleRecord(text: "first"))
        let secondId = try store.insertDeleted(sampleRecord(text: "second"))

        XCTAssertEqual(firstId, secondId)
        XCTAssertEqual(try store.totalRecordCount(), 1)
        let loaded = try XCTUnwrap(store.getDeletedMessage(userId: 1, dialogId: 100, messageId: 42))
        XCTAssertEqual(loaded.text, "first", "existing row must not be overwritten")
    }

    func testSameMessageIdInDifferentTopicOrDialogIsSeparate() throws {
        _ = try store.insertDeleted(sampleRecord(topicId: 0, messageId: 1))
        _ = try store.insertDeleted(sampleRecord(topicId: 5, messageId: 1))
        _ = try store.insertDeleted(sampleRecord(dialogId: 200, messageId: 1))
        _ = try store.insertDeleted(sampleRecord(userId: 2, messageId: 1))

        XCTAssertEqual(try store.totalRecordCount(), 4)
        XCTAssertTrue(try store.existsDeletedMessage(userId: 1, dialogId: 100, topicId: 5, messageId: 1))
        XCTAssertFalse(try store.existsDeletedMessage(userId: 1, dialogId: 100, topicId: 6, messageId: 1))
    }

    func testGetDeletedMessagesRangeAndTopics() throws {
        for id in Int32(1)...Int32(10) {
            _ = try store.insertDeleted(sampleRecord(topicId: 3, messageId: id))
        }
        _ = try store.insertDeleted(sampleRecord(topicId: 4, messageId: 5))

        let page = try store.getDeletedMessages(
            userId: 1, dialogId: 100, topicId: 3, startId: 3, endId: 7, limit: 10
        )
        XCTAssertEqual(page.map(\.messageId), [3, 4, 5, 6, 7])

        let limited = try store.getDeletedMessages(
            userId: 1, dialogId: 100, topicId: 3, startId: 1, endId: 10, limit: 3
        )
        XCTAssertEqual(limited.map(\.messageId), [1, 2, 3])
    }

    func testGroupedMessagesOrderedByMessageId() throws {
        let groupedId: Int64 = 900
        _ = try store.insertDeleted(sampleRecord(messageId: 12, groupedId: groupedId))
        _ = try store.insertDeleted(sampleRecord(messageId: 10, groupedId: groupedId))
        _ = try store.insertDeleted(sampleRecord(messageId: 11, groupedId: groupedId))
        _ = try store.insertDeleted(sampleRecord(messageId: 13, groupedId: 0))

        let grouped = try store.getDeletedMessagesGrouped(userId: 1, dialogId: 100, groupedId: groupedId)
        XCTAssertEqual(grouped.map(\.messageId), [10, 11, 12])
    }

    func testDeleteSingleDeletedMessage() throws {
        _ = try store.insertDeleted(sampleRecord(messageId: 1))
        _ = try store.insertDeleted(sampleRecord(messageId: 2))

        try store.deleteDeletedMessage(userId: 1, dialogId: 100, messageId: 1)

        XCTAssertFalse(try store.existsDeletedMessage(userId: 1, dialogId: 100, messageId: 1))
        XCTAssertTrue(try store.existsDeletedMessage(userId: 1, dialogId: 100, messageId: 2))
    }

    func testEditedRevisionsKeepEveryEditInOrder() throws {
        _ = try store.insertEdited(sampleRecord(text: "v2", entityCreateDate: 2_000))
        _ = try store.insertEdited(sampleRecord(text: "v1", entityCreateDate: 1_000))
        _ = try store.insertEdited(sampleRecord(text: "v3", entityCreateDate: 3_000))

        let revisions = try store.editedRevisions(userId: 1, dialogId: 100, messageId: 42)
        XCTAssertEqual(revisions.map(\.text), ["v1", "v2", "v3"])
        XCTAssertEqual(revisions.map(\.entityCreateDate), [1_000, 2_000, 3_000])

        let latest = try XCTUnwrap(store.latestEditedRevision(userId: 1, dialogId: 100, messageId: 42))
        XCTAssertEqual(latest.text, "v3")
        XCTAssertTrue(try store.hasEditedRevisions(userId: 1, dialogId: 100, messageId: 42))
        XCTAssertFalse(try store.hasEditedRevisions(userId: 1, dialogId: 100, messageId: 43))
    }

    func testUpdateEditedAttachmentPath() throws {
        var first = sampleRecord(text: "v1", entityCreateDate: 1_000)
        first.mediaPath = "/old/path.jpg"
        _ = try store.insertEdited(first)

        var second = sampleRecord(text: "v2", entityCreateDate: 2_000)
        second.mediaPath = "/old/path.jpg"
        _ = try store.insertEdited(second)

        var third = sampleRecord(text: "v3", entityCreateDate: 3_000)
        third.mediaPath = "/other.jpg"
        _ = try store.insertEdited(third)

        try store.updateEditedAttachmentPath(
            userId: 1, dialogId: 100, messageId: 42,
            oldPath: "/old/path.jpg", newPath: "/new/path.jpg"
        )

        let revisions = try store.editedRevisions(userId: 1, dialogId: 100, messageId: 42)
        XCTAssertEqual(revisions.map(\.mediaPath), ["/new/path.jpg", "/new/path.jpg", "/other.jpg"])
    }

    func testNullFieldsRoundTrip() throws {
        let record = AyuMessageRecord(userId: 5, dialogId: -1001, messageId: 9)
        _ = try store.insertDeleted(record)

        let loaded = try XCTUnwrap(store.getDeletedMessage(userId: 5, dialogId: -1001, messageId: 9))
        XCTAssertNil(loaded.text)
        XCTAssertNil(loaded.textEntities)
        XCTAssertNil(loaded.mediaPath)
        XCTAssertNil(loaded.hqThumbPath)
        XCTAssertNil(loaded.documentSerialized)
        XCTAssertNil(loaded.mimeType)
        XCTAssertEqual(loaded.documentType, AyuConstants.DocumentType.none.rawValue)
    }

    func testEmptyBlobRoundTrip() throws {
        var record = sampleRecord()
        record.textEntities = Data()
        _ = try store.insertDeleted(record)

        let loaded = try XCTUnwrap(store.getDeletedMessage(userId: 1, dialogId: 100, messageId: 42))
        XCTAssertEqual(loaded.textEntities, Data())
    }

    func testClearHistory() throws {
        _ = try store.insertDeleted(sampleRecord(userId: 1, dialogId: 100, messageId: 1))
        _ = try store.insertDeleted(sampleRecord(userId: 1, dialogId: 200, messageId: 2))
        _ = try store.insertDeleted(sampleRecord(userId: 2, dialogId: 100, messageId: 3))
        _ = try store.insertEdited(sampleRecord(userId: 1, dialogId: 100, messageId: 4))

        try store.clearHistory(userId: 1, dialogId: 100)
        XCTAssertEqual(try store.totalRecordCount(), 2)

        try store.clearHistory(userId: 1)
        XCTAssertEqual(try store.totalRecordCount(), 1)
        XCTAssertTrue(try store.existsDeletedMessage(userId: 2, dialogId: 100, messageId: 3))
    }

    func testPersistentFileStore() throws {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("ayu-history-\(UUID().uuidString).sqlite")
        defer {
            try? FileManager.default.removeItem(at: url)
            try? FileManager.default.removeItem(at: URL(fileURLWithPath: url.path + "-wal"))
            try? FileManager.default.removeItem(at: URL(fileURLWithPath: url.path + "-shm"))
        }

        do {
            let first = try AyuHistoryStore(path: url.path)
            _ = try first.insertDeleted(sampleRecord(text: "persisted"))
        }

        let second = try AyuHistoryStore(path: url.path)
        let loaded = try XCTUnwrap(second.getDeletedMessage(userId: 1, dialogId: 100, messageId: 42))
        XCTAssertEqual(loaded.text, "persisted")
    }
}
