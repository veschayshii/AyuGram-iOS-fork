import XCTest
@testable import AyuGramCore

final class AyuSettingsTests: XCTestCase {
    private var suiteName: String!
    private var defaults: UserDefaults!
    private var settings: AyuSettings!

    override func setUp() {
        super.setUp()
        suiteName = "ayu.tests.\(UUID().uuidString)"
        defaults = UserDefaults(suiteName: suiteName)!
        defaults.removePersistentDomain(forName: suiteName)
        settings = AyuSettings(suiteName: nil, defaults: defaults)
    }

    override func tearDown() {
        defaults.removePersistentDomain(forName: suiteName)
        settings = nil
        defaults = nil
        suiteName = nil
        super.tearDown()
    }

    func testDefaultsMatchAndroidConfig() {
        XCTAssertTrue(settings.sendReadPackets)
        XCTAssertTrue(settings.sendOnlinePackets)
        XCTAssertTrue(settings.sendUploadProgress)
        XCTAssertFalse(settings.sendOfflinePacketAfterOnline)
        XCTAssertTrue(settings.saveDeletedMessages)
        XCTAssertTrue(settings.saveMessagesHistory)
        XCTAssertTrue(settings.saveMedia)
        XCTAssertTrue(settings.saveMediaInPrivateChats)
        XCTAssertFalse(settings.saveMediaInPublicChannels)
        XCTAssertTrue(settings.saveMediaInPrivateChannels)
        XCTAssertFalse(settings.saveMediaInPublicGroups)
        XCTAssertTrue(settings.saveMediaInPrivateGroups)
        XCTAssertTrue(settings.saveForBots)
        XCTAssertTrue(settings.saveFormatting)
        XCTAssertTrue(settings.saveReactions)
        XCTAssertFalse(settings.regexFiltersEnabled)
        XCTAssertFalse(settings.regexFiltersInChats)
        XCTAssertTrue(settings.regexFiltersCaseInsensitive)
        XCTAssertEqual(settings.deletedMarkText, "🧹")
        XCTAssertEqual(settings.regexFilters, [])
        XCTAssertFalse(settings.isGhostModeActive)
    }

    func testSetGhostModeSetsAllFourFlags() {
        settings.setGhostMode(true)

        XCTAssertFalse(settings.sendReadPackets)
        XCTAssertFalse(settings.sendOnlinePackets)
        XCTAssertFalse(settings.sendUploadProgress)
        XCTAssertTrue(settings.sendOfflinePacketAfterOnline)
        XCTAssertTrue(settings.isGhostModeActive)

        settings.setGhostMode(false)

        XCTAssertTrue(settings.sendReadPackets)
        XCTAssertTrue(settings.sendOnlinePackets)
        XCTAssertTrue(settings.sendUploadProgress)
        XCTAssertFalse(settings.sendOfflinePacketAfterOnline)
        XCTAssertFalse(settings.isGhostModeActive)
    }

    func testToggleGhostMode() {
        settings.toggleGhostMode()
        XCTAssertTrue(settings.isGhostModeActive)
        settings.toggleGhostMode()
        XCTAssertFalse(settings.isGhostModeActive)
    }

    func testGhostModeIsActiveOnlyWhenAllFourFlagsMatch() {
        settings.sendReadPackets = false
        settings.sendOnlinePackets = false
        settings.sendUploadProgress = false
        XCTAssertFalse(settings.isGhostModeActive, "offline packet flag is still missing")

        settings.sendOfflinePacketAfterOnline = true
        XCTAssertTrue(settings.isGhostModeActive)

        settings.sendUploadProgress = true
        XCTAssertFalse(settings.isGhostModeActive)
    }

    func testRegexFilterCRUD() {
        settings.addRegexFilter("first")
        settings.addRegexFilter("second")
        XCTAssertEqual(settings.regexFilters, ["second", "first"])

        settings.editRegexFilter(at: 1, with: "changed")
        XCTAssertEqual(settings.regexFilters, ["second", "changed"])

        settings.removeRegexFilter(at: 0)
        XCTAssertEqual(settings.regexFilters, ["changed"])

        settings.removeRegexFilter(at: 99)
        XCTAssertEqual(settings.regexFilters, ["changed"])
    }

    func testValuesPersistInDefaults() {
        settings.saveDeletedMessages = false
        settings.deletedMarkText = "gone"

        let reloaded = AyuSettings(suiteName: nil, defaults: defaults)
        XCTAssertFalse(reloaded.saveDeletedMessages)
        XCTAssertEqual(reloaded.deletedMarkText, "gone")
    }

    func testResetToDefaults() {
        settings.setGhostMode(true)
        settings.regexFilters = ["keep-me"]

        settings.resetToDefaults()

        XCTAssertFalse(settings.isGhostModeActive)
        XCTAssertTrue(settings.sendReadPackets)
        XCTAssertEqual(settings.regexFilters, ["keep-me"], "reset must not clear filters")
    }
}
