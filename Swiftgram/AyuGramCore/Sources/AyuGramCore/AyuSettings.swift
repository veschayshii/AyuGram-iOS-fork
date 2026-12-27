//
//  AyuSettings.swift
//  AyuGramCore
//
//  Ported from AyuGram4A (Android):
//  TMessagesProj/src/main/java/com/radolyn/ayugram/AyuConfig.java
//
//  This is the source code of AyuGram for iOS.
//  We do not and cannot prevent the use of our code,
//  but be respectful and credit the original author.
//
//  Copyright @Radolyn, 2023-2026
//

import Foundation

public extension Notification.Name {
    /// Posted after any AyuGram setting changes. `object` is the `AyuSettings` instance.
    static let ayuSettingsDidChange = Notification.Name("AyuSettingsDidChange")
    /// Posted after the regex filter list changes. `object` is the `AyuSettings` instance.
    static let ayuRegexFiltersDidChange = Notification.Name("AyuRegexFiltersDidChange")
}

/// Thread-safe, `UserDefaults` backed AyuGram configuration.
///
/// Keys intentionally match the Android client (`ayuconfig` preferences) so the same
/// values can be migrated between platforms.
public final class AyuSettings {
    public enum Key: String, CaseIterable {
        // Ghost essentials
        case sendReadPackets
        case sendOnlinePackets
        case sendUploadProgress
        case sendOfflinePacketAfterOnline
        case markReadAfterSend
        case useScheduledMessages

        // Message edits & deletion history
        case saveDeletedMessages
        case saveMessagesHistory

        // Message saving preferences
        case saveMedia
        case saveMediaInPrivateChats
        case saveMediaInPublicChannels
        case saveMediaInPrivateChannels
        case saveMediaInPublicGroups
        case saveMediaInPrivateGroups
        case saveFormatting
        case saveReactions
        case saveForBots

        // Useful features
        case keepAliveService
        case disableAds
        case localPremium
        case regexFiltersEnabled
        case regexFiltersInChats
        case regexFiltersCaseInsensitive

        // Customization
        case deletedMarkText
        case editedMarkText
        case showGhostToggleInDrawer
        case showKillButtonInDrawer

        // AyuSync
        case syncEnabled
        case syncServerURL
        case syncServerToken
        case useSecureConnection
        case walMode

        // Misc
        case reduceNetworkActivity
    }

    public static let suiteName = "ayuconfig"

    /// Defaults mirror `AyuConfig.loadConfig()` from AyuGram4A.
    public static let defaultValues: [Key: Any] = [
        .sendReadPackets: true,
        .sendOnlinePackets: true,
        .sendUploadProgress: true,
        .sendOfflinePacketAfterOnline: false,
        .markReadAfterSend: true,
        .useScheduledMessages: false,

        .saveDeletedMessages: true,
        .saveMessagesHistory: true,

        .saveMedia: true,
        .saveMediaInPrivateChats: true,
        .saveMediaInPublicChannels: false,
        .saveMediaInPrivateChannels: true,
        .saveMediaInPublicGroups: false,
        .saveMediaInPrivateGroups: true,
        .saveFormatting: true,
        .saveReactions: true,
        .saveForBots: true,

        .keepAliveService: true,
        .disableAds: true,
        .localPremium: false,
        .regexFiltersEnabled: false,
        .regexFiltersInChats: false,
        .regexFiltersCaseInsensitive: true,

        .deletedMarkText: AyuConstants.defaultDeletedMark,
        .editedMarkText: "",

        .showGhostToggleInDrawer: true,
        .showKillButtonInDrawer: false,

        .syncEnabled: false,
        .syncServerURL: AyuConstants.defaultAyusyncServer,
        .syncServerToken: "",
        .useSecureConnection: true,
        .walMode: true,
        .reduceNetworkActivity: false
    ]

    private static let regexFiltersKey = "regexFilters"

    private let defaults: UserDefaults
    private let lock = NSRecursiveLock()

    /// - Parameters:
    ///   - suiteName: Defaults suite. Pass `nil` to use `UserDefaults.standard`.
    ///   - defaults: Explicit defaults instance (mainly for tests). Takes precedence over `suiteName`.
    public init(suiteName: String? = AyuSettings.suiteName, defaults: UserDefaults? = nil) {
        if let defaults {
            self.defaults = defaults
        } else if let suiteName, let suite = UserDefaults(suiteName: suiteName) {
            self.defaults = suite
        } else {
            self.defaults = .standard
        }
        self.defaults.register(defaults: AyuSettings.defaultValues.reduce(into: [String: Any]()) { result, pair in
            result[pair.key.rawValue] = pair.value
        })
        lock.name = "com.radolyn.ayugram.settings"
    }

    // MARK: - Ghost essentials

    public var sendReadPackets: Bool {
        get { bool(.sendReadPackets) }
        set { set(.sendReadPackets, newValue) }
    }

    public var sendOnlinePackets: Bool {
        get { bool(.sendOnlinePackets) }
        set { set(.sendOnlinePackets, newValue) }
    }

    public var sendUploadProgress: Bool {
        get { bool(.sendUploadProgress) }
        set { set(.sendUploadProgress, newValue) }
    }

    public var sendOfflinePacketAfterOnline: Bool {
        get { bool(.sendOfflinePacketAfterOnline) }
        set { set(.sendOfflinePacketAfterOnline, newValue) }
    }

    public var markReadAfterSend: Bool {
        get { bool(.markReadAfterSend) }
        set { set(.markReadAfterSend, newValue) }
    }

    public var useScheduledMessages: Bool {
        get { bool(.useScheduledMessages) }
        set { set(.useScheduledMessages, newValue) }
    }

    // MARK: - Message history

    public var saveDeletedMessages: Bool {
        get { bool(.saveDeletedMessages) }
        set { set(.saveDeletedMessages, newValue) }
    }

    public var saveMessagesHistory: Bool {
        get { bool(.saveMessagesHistory) }
        set { set(.saveMessagesHistory, newValue) }
    }

    // MARK: - Media saving preferences

    public var saveMedia: Bool {
        get { bool(.saveMedia) }
        set { set(.saveMedia, newValue) }
    }

    public var saveMediaInPrivateChats: Bool {
        get { bool(.saveMediaInPrivateChats) }
        set { set(.saveMediaInPrivateChats, newValue) }
    }

    public var saveMediaInPublicChannels: Bool {
        get { bool(.saveMediaInPublicChannels) }
        set { set(.saveMediaInPublicChannels, newValue) }
    }

    public var saveMediaInPrivateChannels: Bool {
        get { bool(.saveMediaInPrivateChannels) }
        set { set(.saveMediaInPrivateChannels, newValue) }
    }

    public var saveMediaInPublicGroups: Bool {
        get { bool(.saveMediaInPublicGroups) }
        set { set(.saveMediaInPublicGroups, newValue) }
    }

    public var saveMediaInPrivateGroups: Bool {
        get { bool(.saveMediaInPrivateGroups) }
        set { set(.saveMediaInPrivateGroups, newValue) }
    }

    public var saveFormatting: Bool {
        get { bool(.saveFormatting) }
        set { set(.saveFormatting, newValue) }
    }

    public var saveReactions: Bool {
        get { bool(.saveReactions) }
        set { set(.saveReactions, newValue) }
    }

    public var saveForBots: Bool {
        get { bool(.saveForBots) }
        set { set(.saveForBots, newValue) }
    }

    // MARK: - Useful features

    public var keepAliveService: Bool {
        get { bool(.keepAliveService) }
        set { set(.keepAliveService, newValue) }
    }

    public var disableAds: Bool {
        get { bool(.disableAds) }
        set { set(.disableAds, newValue) }
    }

    public var localPremium: Bool {
        get { bool(.localPremium) }
        set { set(.localPremium, newValue) }
    }

    public var regexFiltersEnabled: Bool {
        get { bool(.regexFiltersEnabled) }
        set { set(.regexFiltersEnabled, newValue) }
    }

    public var regexFiltersInChats: Bool {
        get { bool(.regexFiltersInChats) }
        set { set(.regexFiltersInChats, newValue) }
    }

    public var regexFiltersCaseInsensitive: Bool {
        get { bool(.regexFiltersCaseInsensitive) }
        set { set(.regexFiltersCaseInsensitive, newValue) }
    }

    // MARK: - Customization

    public var deletedMarkText: String {
        get { string(.deletedMarkText) }
        set { set(.deletedMarkText, newValue) }
    }

    public var editedMarkText: String {
        get { string(.editedMarkText) }
        set { set(.editedMarkText, newValue) }
    }

    public var showGhostToggleInDrawer: Bool {
        get { bool(.showGhostToggleInDrawer) }
        set { set(.showGhostToggleInDrawer, newValue) }
    }

    public var showKillButtonInDrawer: Bool {
        get { bool(.showKillButtonInDrawer) }
        set { set(.showKillButtonInDrawer, newValue) }
    }

    // MARK: - AyuSync / misc

    public var syncEnabled: Bool {
        get { bool(.syncEnabled) }
        set { set(.syncEnabled, newValue) }
    }

    public var syncServerURL: String {
        get { string(.syncServerURL) }
        set { set(.syncServerURL, newValue) }
    }

    public var syncServerToken: String {
        get { string(.syncServerToken) }
        set { set(.syncServerToken, newValue) }
    }

    public var useSecureConnection: Bool {
        get { bool(.useSecureConnection) }
        set { set(.useSecureConnection, newValue) }
    }

    public var walMode: Bool {
        get { bool(.walMode) }
        set { set(.walMode, newValue) }
    }

    public var reduceNetworkActivity: Bool {
        get { bool(.reduceNetworkActivity) }
        set { set(.reduceNetworkActivity, newValue) }
    }

    // MARK: - Regex filters

    /// Raw regex filter patterns stored as a JSON array string, exactly like Android.
    public var regexFilters: [String] {
        get {
            lock.lock()
            defer { lock.unlock() }
            guard let raw = defaults.string(forKey: AyuSettings.regexFiltersKey),
                  let data = raw.data(using: .utf8),
                  let list = try? JSONDecoder().decode([String].self, from: data) else {
                return []
            }
            return list
        }
        set {
            lock.lock()
            if let data = try? JSONEncoder().encode(newValue), let raw = String(data: data, encoding: .utf8) {
                defaults.set(raw, forKey: AyuSettings.regexFiltersKey)
            }
            lock.unlock()
            NotificationCenter.default.post(name: .ayuRegexFiltersDidChange, object: self)
        }
    }

    /// Inserts a new pattern at the top of the list (mirrors `AyuConfig.addFilter`).
    public func addRegexFilter(_ pattern: String) {
        var list = regexFilters
        list.insert(pattern, at: 0)
        regexFilters = list
    }

    /// Replaces the pattern at `index` (mirrors `AyuConfig.editFilter`).
    public func editRegexFilter(at index: Int, with pattern: String) {
        var list = regexFilters
        guard list.indices.contains(index) else { return }
        list[index] = pattern
        regexFilters = list
    }

    /// Removes the pattern at `index` (mirrors `AyuConfig.removeFilter`).
    public func removeRegexFilter(at index: Int) {
        var list = regexFilters
        guard list.indices.contains(index) else { return }
        list.remove(at: index)
        regexFilters = list
    }

    // MARK: - Ghost mode (mirrors AyuConfig.isGhostModeActive / setGhostMode)

    /// Ghost mode is active only when *all* Android conditions match:
    /// no read packets, no online packets, no upload progress, and an offline
    /// packet is sent after being shown as online.
    public var isGhostModeActive: Bool {
        lock.lock()
        defer { lock.unlock() }
        return !sendReadPackets
            && !sendOnlinePackets
            && !sendUploadProgress
            && sendOfflinePacketAfterOnline
    }

    public func setGhostMode(_ enabled: Bool) {
        lock.lock()
        defer { lock.unlock() }
        sendReadPackets = !enabled
        sendOnlinePackets = !enabled
        sendUploadProgress = !enabled
        sendOfflinePacketAfterOnline = enabled
        notifyChange()
    }

    public func toggleGhostMode() {
        setGhostMode(!isGhostModeActive)
    }

    // MARK: - Generic access

    public func bool(_ key: Key) -> Bool {
        lock.lock()
        defer { lock.unlock() }
        if let value = defaults.object(forKey: key.rawValue) as? Bool {
            return value
        }
        return (AyuSettings.defaultValues[key] as? Bool) ?? false
    }

    public func string(_ key: Key) -> String {
        lock.lock()
        defer { lock.unlock() }
        if let value = defaults.string(forKey: key.rawValue) {
            return value
        }
        return (AyuSettings.defaultValues[key] as? String) ?? ""
    }

    public func set(_ key: Key, _ value: Any) {
        lock.lock()
        defaults.set(value, forKey: key.rawValue)
        lock.unlock()
        notifyChange()
    }

    /// Restores every known setting to its default value (does not touch regex filters).
    public func resetToDefaults() {
        lock.lock()
        for (key, value) in AyuSettings.defaultValues {
            defaults.set(value, forKey: key.rawValue)
        }
        lock.unlock()
        notifyChange()
    }

    private func notifyChange() {
        NotificationCenter.default.post(name: .ayuSettingsDidChange, object: self)
    }
}
