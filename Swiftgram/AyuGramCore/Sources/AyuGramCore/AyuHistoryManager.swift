//
//  AyuHistoryManager.swift
//  AyuGramCore
//
//  High level entry point used by the Telegram-iOS adapter.
//  Mirrors the save/decide flow of AyuGram4A's AyuMessagesController
//  and AyuFilter, with all platform specific Telegram types left to the caller.
//
//  This is the source code of AyuGram for iOS.
//  We do not and cannot prevent the use of our code,
//  but be respectful and credit the original author.
//
//  Copyright @Radolyn, 2023-2026
//

import Foundation

/// Coordinates settings, save policy, regex filtering and the local history store.
public final class AyuHistoryManager {
    public let settings: AyuSettings
    public let store: AyuHistoryStore
    public let filter: AyuFilter
    public let ghost: AyuGhostModeController

    private let lock = NSLock()

    public init(settings: AyuSettings, store: AyuHistoryStore) {
        self.settings = settings
        self.store = store
        self.filter = AyuFilter(settings: settings)
        self.ghost = AyuGhostModeController(settings: settings)
        self.lock.name = "com.radolyn.ayugram.historymanager"
    }

    /// Current save policy snapshot.
    public var savePolicy: AyuSavePolicy {
        AyuSavePolicy(settings: settings)
    }

    /// Rebuilds the regex filter cache from settings (call after editing filters
    /// or when `.ayuRegexFiltersDidChange` is posted).
    public func reloadFilters() {
        filter.rebuild(filters: settings.regexFilters, caseInsensitive: settings.regexFiltersCaseInsensitive)
        filter.isEnabled = settings.regexFiltersEnabled
    }

    // MARK: - History recording

    /// Stores a deleted message if the user's rules allow it.
    ///
    /// - Parameters:
    ///   - message: Message snapshot prepared by the adapter.
    ///   - chatKind: Chat kind used for bot / media rules.
    /// - Returns: The stored row id, or `nil` if saving is disabled for this chat.
    @discardableResult
    public func recordDeletedMessage(
        _ message: AyuMessageRecord,
        chatKind: AyuChatKind
    ) throws -> Int64? {
        let decision = savePolicy.decision(for: .deleted, chatKind: chatKind)
        guard decision.saveMessage else { return nil }
        var record = message
        sanitize(&record, decision: decision)
        return try store.insertDeleted(record)
    }

    /// Stores an edit revision if the user's rules allow it.
    @discardableResult
    public func recordEditedMessage(
        _ message: AyuMessageRecord,
        chatKind: AyuChatKind
    ) throws -> Int64? {
        let decision = savePolicy.decision(for: .edited, chatKind: chatKind)
        guard decision.saveMessage else { return nil }
        var record = message
        sanitize(&record, decision: decision)
        return try store.insertEdited(record)
    }

    private func sanitize(_ record: inout AyuMessageRecord, decision: AyuSaveDecision) {
        if !decision.saveFormatting {
            record.textEntities = nil
        }
        if !decision.saveMedia {
            record.mediaPath = nil
            record.hqThumbPath = nil
        }
        // Reactions live in a separate table in AyuGram4A; the base record has
        // no reaction payload to strip here.
        if record.entityCreateDate == 0 {
            record.entityCreateDate = Int64(Date().timeIntervalSince1970 * 1000)
        }
    }

    // MARK: - Filtering

    /// Whether a message should be hidden by regex filters.
    public func isMessageFiltered(text: String?, dialogId: Int64, messageId: Int32) -> Bool {
        guard settings.regexFiltersEnabled else { return false }
        return filter.isFiltered(text: text, dialogId: dialogId, messageId: messageId)
    }

    /// Whether regex filters apply to the chat list as well as to chats.
    public var filtersApplyInChatList: Bool {
        settings.regexFiltersEnabled && settings.regexFiltersInChats
    }

    // MARK: - Marks

    /// Text appended/prepended to a deleted message in the chat.
    public var deletedMark: String {
        let value = settings.deletedMarkText
        return value.isEmpty ? AyuConstants.defaultDeletedMark : value
    }

    /// Text inserted next to edited messages. Empty means "use localized default".
    public var editedMark: String {
        settings.editedMarkText
    }
}
