import XCTest
@testable import AyuGramCore

final class GhostModePolicyTests: XCTestCase {
    private var suiteName: String!
    private var defaults: UserDefaults!
    private var settings: AyuSettings!

    override func setUp() {
        super.setUp()
        suiteName = "ayu.ghost.tests.\(UUID().uuidString)"
        defaults = UserDefaults(suiteName: suiteName)!
        defaults.removePersistentDomain(forName: suiteName)
        settings = AyuSettings(suiteName: nil, defaults: defaults)
    }

    override func tearDown() {
        defaults.removePersistentDomain(forName: suiteName)
        settings = nil
        defaults = nil
        super.tearDown()
    }

    func testDefaultPolicyIsNotGhostMode() {
        let policy = AyuGhostPolicy(settings: settings)
        XCTAssertFalse(policy.isGhostModeActive)
        XCTAssertTrue(policy.shouldSendReadPackets())
        XCTAssertTrue(policy.shouldSendOnlinePackets())
        XCTAssertTrue(policy.shouldSendUploadProgress())
        XCTAssertFalse(policy.shouldSendOfflinePacketAfterOnline())
        XCTAssertTrue(policy.shouldSendPresenceUpdates())
    }

    func testGhostModeDisablesPresenceAndReceipts() {
        settings.setGhostMode(true)
        let policy = AyuGhostPolicy(settings: settings)

        XCTAssertTrue(policy.isGhostModeActive)
        XCTAssertFalse(policy.shouldSendReadPackets())
        XCTAssertFalse(policy.shouldSendOnlinePackets())
        XCTAssertFalse(policy.shouldSendUploadProgress())
        XCTAssertTrue(policy.shouldSendOfflinePacketAfterOnline())
        XCTAssertFalse(policy.shouldSendPresenceUpdates())
    }

    func testTemporaryReadOverride() {
        settings.setGhostMode(true)
        let controller = AyuGhostModeController(settings: settings)

        XCTAssertFalse(controller.shouldSendReadPackets())

        controller.withTemporaryReadAllowance {
            XCTAssertTrue(controller.shouldSendReadPackets())
            XCTAssertFalse(controller.shouldSendOnlinePackets(), "other ghost flags stay untouched")
        }

        XCTAssertFalse(controller.shouldSendReadPackets())
    }

    func testTemporaryReadOverrideIsReferenceCounted() {
        settings.setGhostMode(true)
        let controller = AyuGhostModeController(settings: settings)

        controller.withTemporaryReadAllowance {
            controller.withTemporaryReadAllowance {
                XCTAssertTrue(controller.shouldSendReadPackets())
            }
            XCTAssertTrue(controller.shouldSendReadPackets(), "outer allowance still active")
        }
        XCTAssertFalse(controller.shouldSendReadPackets())
    }

    func testTemporaryReadOverrideRestoredAfterThrow() {
        settings.setGhostMode(true)
        let controller = AyuGhostModeController(settings: settings)

        struct DummyError: Error {}
        XCTAssertThrowsError(try controller.withTemporaryReadAllowance {
            throw DummyError()
        })
        XCTAssertFalse(controller.shouldSendReadPackets())
    }

    func testMarkReadAfterSendFlag() {
        XCTAssertTrue(AyuGhostPolicy(settings: settings).shouldMarkReadAfterSend())
        settings.markReadAfterSend = false
        XCTAssertFalse(AyuGhostPolicy(settings: settings).shouldMarkReadAfterSend())
    }
}
