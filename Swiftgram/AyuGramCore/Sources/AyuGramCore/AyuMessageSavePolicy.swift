//
//  AyuMessageSavePolicy.swift
//  AyuGramCore
//
//  Ported from AyuGram4A (Android):
//  AyuConfig.saveDeletedMessageFor / saveEditedMessageFor,
//  AyuSavePreferences.java and the per-chat-type media switches.
//
//  This is the source code of AyuGram for iOS.
//  We do not and cannot prevent the use of our code,
//  but be respectful and credit the original author.
//
//  Copyright @Radolyn, 2023-2026
//

import Foundation

/// Kind of chat used by the saving rules.
public enum AyuChatKind: String, Codable, CaseIterable, Sendable {
    case privateChat
    case bot
    case publicChannel
    case privateChannel
    case publicGroup
    case privateGroup
}

/// Decides whether a deleted/edited message may be stored and whether its
/// media may be downloaded, based on the user's AyuGram preferences.
public struct AyuSavePolicy: Equatable, Sendable {
    public var saveDeletedMessages: Bool
    public var saveMessagesHistory: Bool
    public var saveForBots: Bool

    public var saveMedia: Bool
    public var saveMediaInPrivateChats: Bool
    public var saveMediaInPublicChannels: Bool
    public var saveMediaInPrivateChannels: Bool
    public var saveMediaInPublicGroups: Bool
    public var saveMediaInPrivateGroups: Bool

    public var saveFormatting: Bool
    public var saveReactions: Bool

    public init(settings: AyuSettings) {
        self.saveDeletedMessages = settings.saveDeletedMessages
        self.saveMessagesHistory = settings.saveMessagesHistory
        self.saveForBots = settings.saveForBots
        self.saveMedia = settings.saveMedia
        self.saveMediaInPrivateChats = settings.saveMediaInPrivateChats
        self.saveMediaInPublicChannels = settings.saveMediaInPublicChannels
        self.saveMediaInPrivateChannels = settings.saveMediaInPrivateChannels
        self.saveMediaInPublicGroups = settings.saveMediaInPublicGroups
        self.saveMediaInPrivateGroups = settings.saveMediaInPrivateGroups
        self.saveFormatting = settings.saveFormatting
        self.saveReactions = settings.saveReactions
    }

    // MARK: - Deleted / edited messages

    /// Mirrors `AyuConfig.saveDeletedMessageFor(accountId, dialogId)`.
    public func shouldSaveDeletedMessage(chatKind: AyuChatKind) -> Bool {
        guard saveDeletedMessages else { return false }
        return shouldSaveForChatKind(chatKind)
    }

    /// Mirrors `AyuConfig.saveEditedMessageFor(accountId, dialogId)`.
    public func shouldSaveEditedMessage(chatKind: AyuChatKind) -> Bool {
        guard saveMessagesHistory else { return false }
        return shouldSaveForChatKind(chatKind)
    }

    private func shouldSaveForChatKind(_ kind: AyuChatKind) -> Bool {
        if kind == .bot {
            return saveForBots
        }
        return true
    }

    // MARK: - Media

    /// Whether media files of the given chat kind should be downloaded and kept.
    public func shouldSaveMedia(chatKind: AyuChatKind) -> Bool {
        guard saveMedia else { return false }
        switch chatKind {
        case .privateChat:
            return saveMediaInPrivateChats
        case .bot:
            return saveForBots && saveMediaInPrivateChats
        case .publicChannel:
            return saveMediaInPublicChannels
        case .privateChannel:
            return saveMediaInPrivateChannels
        case .publicGroup:
            return saveMediaInPublicGroups
        case .privateGroup:
            return saveMediaInPrivateGroups
        }
    }

    /// Whether message entities (formatting) should be persisted.
    public var shouldSaveFormatting: Bool {
        saveFormatting
    }

    /// Whether reactions should be persisted with the deleted message.
    public var shouldSaveReactions: Bool {
        saveReactions
    }

    /// Combined decision: store the message and optionally its media.
    public func decision(for event: AyuHistoryEvent, chatKind: AyuChatKind) -> AyuSaveDecision {
        switch event {
        case .deleted:
            return AyuSaveDecision(
                saveMessage: shouldSaveDeletedMessage(chatKind: chatKind),
                saveMedia: shouldSaveDeletedMessage(chatKind: chatKind) && shouldSaveMedia(chatKind: chatKind),
                saveFormatting: saveFormatting,
                saveReactions: saveReactions
            )
        case .edited:
            return AyuSaveDecision(
                saveMessage: shouldSaveEditedMessage(chatKind: chatKind),
                saveMedia: shouldSaveEditedMessage(chatKind: chatKind) && shouldSaveMedia(chatKind: chatKind),
                saveFormatting: saveFormatting,
                saveReactions: saveReactions
            )
        }
    }
}

public enum AyuHistoryEvent: String, Codable, Sendable {
    case deleted
    case edited
}

public struct AyuSaveDecision: Equatable, Sendable {
    public var saveMessage: Bool
    public var saveMedia: Bool
    public var saveFormatting: Bool
    public var saveReactions: Bool

    public init(saveMessage: Bool, saveMedia: Bool, saveFormatting: Bool, saveReactions: Bool) {
        self.saveMessage = saveMessage
        self.saveMedia = saveMedia
        self.saveFormatting = saveFormatting
        self.saveReactions = saveReactions
    }
}
