import XCTest
@testable import AyuGramCore

final class AyuSavePolicyTests: XCTestCase {
    private var suiteName: String!
    private var defaults: UserDefaults!
    private var settings: AyuSettings!
    private var store: AyuHistoryStore!
    private var manager: AyuHistoryManager!

    override func setUpWithError() throws {
        try super.setUpWithError()
        suiteName = "ayu.save.tests.\(UUID().uuidString)"
        defaults = UserDefaults(suiteName: suiteName)!
        defaults.removePersistentDomain(forName: suiteName)
        settings = AyuSettings(suiteName: nil, defaults: defaults)
        store = try AyuHistoryStore(inMemory: true)
        manager = AyuHistoryManager(settings: settings, store: store)
    }

    override func tearDown() {
        manager = nil
        store = nil
        settings = nil
        defaults = nil
        suiteName = nil
        super.tearDown()
    }

    private func record(messageId: Int32 = 1, text: String = "msg") -> AyuMessageRecord {
        AyuMessageRecord(
            userId: 1,
            dialogId: 100,
            messageId: messageId,
            text: text,
            textEntities: Data([1]),
            mediaPath: "/tmp/file.jpg",
            hqThumbPath: "/tmp/thumb.jpg"
        )
    }

    func testDefaultPolicySavesRegularChatsAndBots() {
        let policy = AyuSavePolicy(settings: settings)
        XCTAssertTrue(policy.shouldSaveDeletedMessage(chatKind: .privateChat))
        XCTAssertTrue(policy.shouldSaveEditedMessage(chatKind: .publicChannel))
        XCTAssertTrue(policy.shouldSaveDeletedMessage(chatKind: .bot))
        XCTAssertTrue(policy.shouldSaveEditedMessage(chatKind: .bot))
    }

    func testSaveForBotsCanBeDisabled() {
        settings.saveForBots = false
        let policy = AyuSavePolicy(settings: settings)
        XCTAssertFalse(policy.shouldSaveDeletedMessage(chatKind: .bot))
        XCTAssertFalse(policy.shouldSaveEditedMessage(chatKind: .bot))
        XCTAssertTrue(policy.shouldSaveDeletedMessage(chatKind: .privateChat))

        settings.saveForBots = true
        XCTAssertTrue(AyuSavePolicy(settings: settings).shouldSaveDeletedMessage(chatKind: .bot))
    }

    func testDisablingHistoryFlags() {
        settings.saveDeletedMessages = false
        settings.saveMessagesHistory = false
        let policy = AyuSavePolicy(settings: settings)

        XCTAssertFalse(policy.shouldSaveDeletedMessage(chatKind: .privateChat))
        XCTAssertFalse(policy.shouldSaveEditedMessage(chatKind: .privateChat))
    }

    func testMediaRulesPerChatKind() {
        let policy = AyuSavePolicy(settings: settings)
        XCTAssertTrue(policy.shouldSaveMedia(chatKind: .privateChat))
        XCTAssertFalse(policy.shouldSaveMedia(chatKind: .publicChannel))
        XCTAssertTrue(policy.shouldSaveMedia(chatKind: .privateChannel))
        XCTAssertFalse(policy.shouldSaveMedia(chatKind: .publicGroup))
        XCTAssertTrue(policy.shouldSaveMedia(chatKind: .privateGroup))
        XCTAssertTrue(policy.shouldSaveMedia(chatKind: .bot))

        settings.saveMedia = false
        XCTAssertFalse(AyuSavePolicy(settings: settings).shouldSaveMedia(chatKind: .privateChat))
    }

    func testDecisionForDeletedAndEdited() {
        settings.saveForBots = true
        let policy = AyuSavePolicy(settings: settings)

        let deleted = policy.decision(for: .deleted, chatKind: .publicGroup)
        XCTAssertTrue(deleted.saveMessage)
        XCTAssertFalse(deleted.saveMedia, "public groups media saving is disabled by default")
        XCTAssertTrue(deleted.saveFormatting)
        XCTAssertTrue(deleted.saveReactions)

        let edited = policy.decision(for: .edited, chatKind: .bot)
        XCTAssertTrue(edited.saveMessage)
        XCTAssertTrue(edited.saveMedia)

        settings.saveReactions = false
        XCTAssertFalse(AyuSavePolicy(settings: settings).decision(for: .edited, chatKind: .bot).saveReactions)
    }

    func testManagerRecordsDeletedMessageAccordingToPolicy() throws {
        settings.saveForBots = true
        try manager.recordDeletedMessage(record(messageId: 7, text: "deleted"), chatKind: .privateChat)

        let saved = try XCTUnwrap(store.getDeletedMessage(userId: 1, dialogId: 100, messageId: 7))
        XCTAssertEqual(saved.text, "deleted")
        XCTAssertNotEqual(saved.entityCreateDate, 0, "creation date must be filled automatically")
    }

    func testManagerSkipsBotsWhenSaveForBotsDisabled() throws {
        settings.saveForBots = false
        let id = try manager.recordDeletedMessage(record(messageId: 8), chatKind: .bot)
        XCTAssertNil(id)
        XCTAssertEqual(try store.totalRecordCount(), 0)
    }

    func testManagerStripsFormattingAndMediaWhenDisabled() throws {
        settings.saveFormatting = false
        settings.saveMedia = false

        try manager.recordDeletedMessage(record(messageId: 9, text: "plain"), chatKind: .privateChat)

        let saved = try XCTUnwrap(store.getDeletedMessage(userId: 1, dialogId: 100, messageId: 9))
        XCTAssertNil(saved.textEntities)
        XCTAssertNil(saved.mediaPath)
        XCTAssertNil(saved.hqThumbPath)
    }

    func testManagerRecordsEveryEditRevision() throws {
        try manager.recordEditedMessage(record(messageId: 5, text: "v1"), chatKind: .privateChat)
        var second = record(messageId: 5, text: "v2")
        second.entityCreateDate = Int64(Date().timeIntervalSince1970 * 1000) + 10_000
        try manager.recordEditedMessage(second, chatKind: .privateChat)

        let revisions = try store.editedRevisions(userId: 1, dialogId: 100, messageId: 5)
        XCTAssertEqual(revisions.map(\.text), ["v1", "v2"])
        XCTAssertEqual(revisions.count, 2)
    }

    func testMarks() {
        XCTAssertEqual(manager.deletedMark, "🧹")
        settings.deletedMarkText = ""
        XCTAssertEqual(manager.deletedMark, "🧹", "empty mark falls back to default")
        settings.deletedMarkText = "🗑"
        XCTAssertEqual(manager.deletedMark, "🗑")
        XCTAssertEqual(manager.editedMark, "")
        settings.editedMarkText = "(edited)"
        XCTAssertEqual(manager.editedMark, "(edited)")
    }

    func testManagerFilterRespectsFeatureFlag() {
        settings.regexFilters = ["bad"]
        settings.regexFiltersEnabled = false
        manager.reloadFilters()
        XCTAssertFalse(manager.isMessageFiltered(text: "bad", dialogId: 1, messageId: 1))

        settings.regexFiltersEnabled = true
        manager.reloadFilters()
        XCTAssertTrue(manager.isMessageFiltered(text: "bad", dialogId: 1, messageId: 1))
    }

    func testFiltersApplyInChatListFlag() {
        settings.regexFiltersEnabled = true
        settings.regexFiltersInChats = false
        XCTAssertFalse(manager.filtersApplyInChatList)
        settings.regexFiltersInChats = true
        XCTAssertTrue(manager.filtersApplyInChatList)
    }
}
