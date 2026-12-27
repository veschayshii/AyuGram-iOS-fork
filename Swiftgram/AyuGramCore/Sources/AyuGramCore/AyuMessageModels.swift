//
//  AyuMessageModels.swift
//  AyuGramCore
//
//  Ported from AyuGram4A (Android):
//  database/entities/AyuMessageBase.java, DeletedMessage.java, EditedMessage.java
//  and AyuGramDesktop Telegram/SourceFiles/ayu/data/entities.h
//
//  This is the source code of AyuGram for iOS.
//  We do not and cannot prevent the use of our code,
//  but be respectful and credit the original author.
//
//  Copyright @Radolyn, 2023-2026
//

import Foundation

/// Stored copy of a deleted or edited message.
///
/// Field names and semantics match `AyuMessageBase` from AyuGram4A.
/// Binary TL-serialized payloads (`textEntities`, `documentSerialized`, ...)
/// are kept as opaque `Data` in the core layer; the Telegram-iOS adapter is
/// responsible for encoding/decoding them.
public struct AyuMessageRecord: Codable, Equatable, Sendable {
    /// Database primary key (SQLite `fakeId`, autoincrement). `nil` before insert.
    public var fakeId: Int64?

    public var userId: Int64
    public var dialogId: Int64
    public var groupedId: Int64
    public var peerId: Int64
    public var fromId: Int64
    public var topicId: Int64
    public var messageId: Int32
    public var date: Int32

    public var flags: Int32

    public var editDate: Int32
    public var views: Int32

    // Forward info
    public var fwdFlags: Int32
    public var fwdFromId: Int64
    public var fwdName: String?
    public var fwdDate: Int32
    public var fwdPostAuthor: String?

    // Reply info
    public var replyFlags: Int32
    public var replyMessageId: Int32
    public var replyPeerId: Int64
    public var replyTopId: Int32
    public var replyForumTopic: Bool

    /// Milliseconds since 1970, used to order edit revisions.
    public var entityCreateDate: Int64

    public var text: String?
    /// TL-serialized `Vector<MessageEntity>`.
    public var textEntities: Data?
    /// Full local path to saved media, if any.
    public var mediaPath: String?
    /// Full local path to saved HQ thumbnail, if any.
    public var hqThumbPath: String?
    /// One of `AyuConstants.DocumentType` raw values.
    public var documentType: Int32
    /// TL-serialized `Document` (used for stickers).
    public var documentSerialized: Data?
    /// TL-serialized thumbnails (used for video and similar).
    public var thumbsSerialized: Data?
    /// TL-serialized document attributes (used for video/voice and similar).
    public var documentAttributesSerialized: Data?
    public var mimeType: String?

    public init(
        fakeId: Int64? = nil,
        userId: Int64,
        dialogId: Int64,
        groupedId: Int64 = 0,
        peerId: Int64 = 0,
        fromId: Int64 = 0,
        topicId: Int64 = 0,
        messageId: Int32,
        date: Int32 = 0,
        flags: Int32 = 0,
        editDate: Int32 = 0,
        views: Int32 = 0,
        fwdFlags: Int32 = 0,
        fwdFromId: Int64 = 0,
        fwdName: String? = nil,
        fwdDate: Int32 = 0,
        fwdPostAuthor: String? = nil,
        replyFlags: Int32 = 0,
        replyMessageId: Int32 = 0,
        replyPeerId: Int64 = 0,
        replyTopId: Int32 = 0,
        replyForumTopic: Bool = false,
        entityCreateDate: Int64 = 0,
        text: String? = nil,
        textEntities: Data? = nil,
        mediaPath: String? = nil,
        hqThumbPath: String? = nil,
        documentType: Int32 = AyuConstants.DocumentType.none.rawValue,
        documentSerialized: Data? = nil,
        thumbsSerialized: Data? = nil,
        documentAttributesSerialized: Data? = nil,
        mimeType: String? = nil
    ) {
        self.fakeId = fakeId
        self.userId = userId
        self.dialogId = dialogId
        self.groupedId = groupedId
        self.peerId = peerId
        self.fromId = fromId
        self.topicId = topicId
        self.messageId = messageId
        self.date = date
        self.flags = flags
        self.editDate = editDate
        self.views = views
        self.fwdFlags = fwdFlags
        self.fwdFromId = fwdFromId
        self.fwdName = fwdName
        self.fwdDate = fwdDate
        self.fwdPostAuthor = fwdPostAuthor
        self.replyFlags = replyFlags
        self.replyMessageId = replyMessageId
        self.replyPeerId = replyPeerId
        self.replyTopId = replyTopId
        self.replyForumTopic = replyForumTopic
        self.entityCreateDate = entityCreateDate
        self.text = text
        self.textEntities = textEntities
        self.mediaPath = mediaPath
        self.hqThumbPath = hqThumbPath
        self.documentType = documentType
        self.documentSerialized = documentSerialized
        self.thumbsSerialized = thumbsSerialized
        self.documentAttributesSerialized = documentAttributesSerialized
        self.mimeType = mimeType
    }

    /// Convenience: document type as enum.
    public var document: AyuConstants.DocumentType? {
        get { AyuConstants.DocumentType(rawValue: documentType) }
        set { documentType = newValue?.rawValue ?? AyuConstants.DocumentType.none.rawValue }
    }
}

/// Semantic alias: a message that was deleted by its author and kept locally.
public typealias AyuDeletedMessage = AyuMessageRecord

/// Semantic alias: an edit revision of a message.
public typealias AyuEditedMessage = AyuMessageRecord
