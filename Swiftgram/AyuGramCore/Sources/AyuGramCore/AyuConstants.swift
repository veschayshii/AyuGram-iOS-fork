//
//  AyuConstants.swift
//  AyuGramCore
//
//  Ported from AyuGram4A (Android):
//  TMessagesProj/src/main/java/com/radolyn/ayugram/AyuConstants.java
//
//  This is the source code of AyuGram for iOS.
//  We do not and cannot prevent the use of our code,
//  but be respectful and credit the original author.
//
//  Copyright @Radolyn, 2023-2026
//

import Foundation

public enum AyuConstants {
    /// Official AyuGram channels (user ids).
    public static let officialChannels: [Int64] = [
        1_905_581_924, // @ayugramchat
        1_794_457_129, // @ayugram1338
        1_434_550_607  // @radolyn
    ]

    /// AyuGram developers (user ids).
    public static let developers: [Int64] = [
        139_303_278,   // @alexeyzavar
        778_327_202,   // @sharapagorg
        963_494_570,   // @Zanko_no_tachi
        238_292_700,   // @MaxPlays
        1_795_176_335  // @radolyn_services
    ]

    // MARK: - Document types

    public enum DocumentType: Int32, Codable, CaseIterable {
        case none = 0
        case photo = 1
        case sticker = 2
        case file = 3
    }

    // MARK: - Sync / preferences constants

    public static let defaultDeletedMark = "🧹"
    public static let defaultAyusyncServer = "ayusync.cloud"
    public static let defaultAyusyncDevServer = "ayusync-dev.radolyn.com:5000"

    public static let ayuDatabaseName = "ayu-data"
    public static let appName = "AyuGram"
    public static let appGitHub = "AyuGram/AyuGram4A"
}
