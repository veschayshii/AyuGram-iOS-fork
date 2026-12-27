import XCTest
@testable import AyuGramCore

final class AyuFilterTests: XCTestCase {
    func testMatchesRegexFindSemantics() {
        let filter = AyuFilter(filters: ["spam\\d+"], enabled: true, caseInsensitive: false)
        XCTAssertTrue(filter.isFiltered(text: "buy spam123 now"))
        XCTAssertFalse(filter.isFiltered(text: "buy ham123 now"))
    }

    func testCaseInsensitiveFlag() {
        let insensitive = AyuFilter(filters: ["promo"], enabled: true, caseInsensitive: true)
        XCTAssertTrue(insensitive.isFiltered(text: "PROMO code"))

        let sensitive = AyuFilter(filters: ["promo"], enabled: true, caseInsensitive: false)
        XCTAssertFalse(sensitive.isFiltered(text: "PROMO code"))
        XCTAssertTrue(sensitive.isFiltered(text: "promo code"))
    }

    func testMultilineAnchors() {
        let filter = AyuFilter(filters: ["^secret"], enabled: true, caseInsensitive: false)
        XCTAssertTrue(filter.isFiltered(text: "first line\nsecret second line"))
        XCTAssertFalse(filter.isFiltered(text: "first secret line"))
    }

    func testDisabledFilterNeverMatches() {
        let filter = AyuFilter(filters: ["anything"], enabled: false, caseInsensitive: true)
        XCTAssertFalse(filter.isFiltered(text: "anything"))
        XCTAssertFalse(filter.isFiltered(text: "anything", dialogId: 1, messageId: 2))
    }

    func testEmptyTextIsNeverFiltered() {
        let filter = AyuFilter(filters: [".*"], enabled: true, caseInsensitive: true)
        XCTAssertFalse(filter.isFiltered(text: ""))
        XCTAssertFalse(filter.isFiltered(text: nil))
        XCTAssertFalse(filter.isFiltered(text: "", dialogId: 1, messageId: 1))
    }

    func testCachingAndInvalidation() {
        let filter = AyuFilter(filters: ["bad"], enabled: true, caseInsensitive: true)
        XCTAssertTrue(filter.isFiltered(text: "bad word", dialogId: 10, messageId: 5))
        XCTAssertTrue(filter.isFiltered(text: nil, dialogId: 10, messageId: 5), "cached result wins")

        filter.invalidate(dialogId: 10)
        XCTAssertFalse(filter.isFiltered(text: nil, dialogId: 10, messageId: 5))
    }

    func testGroupedCache() {
        let filter = AyuFilter(filters: [], enabled: true, caseInsensitive: true)
        filter.cacheGroupedResult(true, dialogId: 1, messageIds: [10, 11, 12])
        XCTAssertTrue(filter.isFiltered(text: nil, dialogId: 1, messageId: 11))
        XCTAssertFalse(filter.isFiltered(text: nil, dialogId: 1, messageId: 13))
    }

    func testInvalidPatternIsSkipped() {
        let filter = AyuFilter(filters: ["(unclosed", "valid"], enabled: true, caseInsensitive: true)
        XCTAssertEqual(filter.patternCount, 1)
        XCTAssertTrue(filter.isFiltered(text: "this is valid"))
    }

    func testRebuildClearsCacheAndReplacesPatterns() {
        let filter = AyuFilter(filters: ["old"], enabled: true, caseInsensitive: true)
        XCTAssertTrue(filter.isFiltered(text: "old", dialogId: 1, messageId: 1))

        filter.rebuild(filters: ["new"], caseInsensitive: false)
        XCTAssertFalse(filter.isFiltered(text: "old", dialogId: 1, messageId: 1))
        XCTAssertTrue(filter.isFiltered(text: "new", dialogId: 1, messageId: 2))
    }

    func testInitFromSettings() {
        let suite = "ayu.filter.tests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defaults.removePersistentDomain(forName: suite)
        let settings = AyuSettings(suiteName: nil, defaults: defaults)
        settings.regexFiltersEnabled = true
        settings.regexFiltersCaseInsensitive = false
        settings.regexFilters = ["Stop"]

        let filter = AyuFilter(settings: settings)
        XCTAssertTrue(filter.isEnabled)
        XCTAssertTrue(filter.isFiltered(text: "Stop"))
        XCTAssertFalse(filter.isFiltered(text: "stop"))
    }
}
