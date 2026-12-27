//
//  AyuFilter.swift
//  AyuGramCore
//
//  Ported from AyuGram4A (Android):
//  TMessagesProj/src/main/java/com/radolyn/ayugram/AyuFilter.java
//
//  This is the source code of AyuGram for iOS.
//  We do not and cannot prevent the use of our code,
//  but be respectful and credit the original author.
//
//  Copyright @Radolyn, 2023-2026
//

import Foundation

/// Regex-based content filter for hiding messages.
///
/// Mirrors Android behaviour: patterns are compiled with `MULTILINE`
/// (`anchorsMatchLines`) and optionally `CASE_INSENSITIVE`, matching uses
/// "find" semantics (a match anywhere in the text hides the message), and
/// results are cached per dialog/message id.
public final class AyuFilter {
    private let lock = NSLock()
    private var regexes: [NSRegularExpression] = []
    private var cache: [Int64: [Int32: Bool]] = [:]
    private var enabled: Bool
    private var caseInsensitive: Bool

    public init(filters: [String] = [], enabled: Bool = true, caseInsensitive: Bool = true) {
        self.enabled = enabled
        self.caseInsensitive = caseInsensitive
        self.lock.name = "com.radolyn.ayugram.filter"
        rebuild(filters: filters, caseInsensitive: caseInsensitive)
    }

    public convenience init(settings: AyuSettings) {
        self.init(
            filters: settings.regexFilters,
            enabled: settings.regexFiltersEnabled,
            caseInsensitive: settings.regexFiltersCaseInsensitive
        )
    }

    // MARK: - Configuration

    public var isEnabled: Bool {
        get {
            lock.lock()
            defer { lock.unlock() }
            return enabled
        }
        set {
            lock.lock()
            enabled = newValue
            lock.unlock()
        }
    }

    /// Recompiles all patterns and drops the cached results.
    /// Invalid regular expressions are skipped rather than crashing the app.
    public func rebuild(filters: [String], caseInsensitive: Bool? = nil) {
        lock.lock()
        defer { lock.unlock() }
        if let caseInsensitive {
            self.caseInsensitive = caseInsensitive
        }
        var compiled: [NSRegularExpression] = []
        for pattern in filters {
            if let regex = AyuFilter.compile(pattern, caseInsensitive: self.caseInsensitive) {
                compiled.append(regex)
            }
        }
        regexes = compiled
        cache.removeAll(keepingCapacity: true)
    }

    /// Rebuilds from the current settings.
    public func rebuild(from settings: AyuSettings) {
        lock.lock()
        enabled = settings.regexFiltersEnabled
        lock.unlock()
        rebuild(filters: settings.regexFilters, caseInsensitive: settings.regexFiltersCaseInsensitive)
    }

    public func clearCache() {
        lock.lock()
        cache.removeAll(keepingCapacity: true)
        lock.unlock()
    }

    /// Number of successfully compiled patterns.
    public var patternCount: Int {
        lock.lock()
        defer { lock.unlock() }
        return regexes.count
    }

    public static func compile(_ pattern: String, caseInsensitive: Bool) -> NSRegularExpression? {
        var options: NSRegularExpression.Options = [.anchorsMatchLines]
        if caseInsensitive {
            options.insert(.caseInsensitive)
        }
        return try? NSRegularExpression(pattern: pattern, options: options)
    }

    // MARK: - Matching

    /// Returns `true` if `text` matches any filter pattern (no cache involved).
    public func isFiltered(text: String?) -> Bool {
        lock.lock()
        let isEnabled = enabled
        let regexes = self.regexes
        lock.unlock()

        guard isEnabled, let text, !text.isEmpty else {
            return false
        }

        let range = NSRange(text.startIndex..<text.endIndex, in: text)
        for regex in regexes where regex.firstMatch(in: text, options: [], range: range) != nil {
            return true
        }
        return false
    }

    /// Returns `true` if the message is filtered, caching the result per
    /// `(dialogId, messageId)`. An empty text is never filtered.
    public func isFiltered(text: String?, dialogId: Int64, messageId: Int32) -> Bool {
        lock.lock()
        let isEnabled = enabled
        if !isEnabled {
            lock.unlock()
            return false
        }
        if let cached = cache[dialogId]?[messageId] {
            lock.unlock()
            return cached
        }
        let regexes = self.regexes
        lock.unlock()

        let result: Bool
        if let text, !text.isEmpty, !regexes.isEmpty {
            let range = NSRange(text.startIndex..<text.endIndex, in: text)
            result = regexes.contains { $0.firstMatch(in: text, options: [], range: range) != nil }
        } else {
            result = false
        }

        lock.lock()
        cache[dialogId, default: [:]][messageId] = result
        lock.unlock()
        return result
    }

    /// Marks every message id of a grouped message set with the same result,
    /// matching AyuGram4A's album handling.
    public func cacheGroupedResult(
        _ result: Bool,
        dialogId: Int64,
        messageIds: [Int32]
    ) {
        guard !messageIds.isEmpty else { return }
        lock.lock()
        for id in messageIds {
            cache[dialogId, default: [:]][id] = result
        }
        lock.unlock()
    }

    /// Forgets cached results for a specific dialog (e.g. when leaving it).
    public func invalidate(dialogId: Int64) {
        lock.lock()
        cache.removeValue(forKey: dialogId)
        lock.unlock()
    }
}
