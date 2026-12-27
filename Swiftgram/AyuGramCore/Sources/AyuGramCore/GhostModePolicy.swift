//
//  GhostModePolicy.swift
//  AyuGramCore
//
//  Ported from AyuGram4A (Android):
//  AyuConfig.java (ghost flags), AyuGhostUtils.java, AyuState.java
//
//  This is the source code of AyuGram for iOS.
//  We do not and cannot prevent the use of our code,
//  but be respectful and credit the original author.
//
//  Copyright @Radolyn, 2023-2026
//

import Foundation

/// Immutable snapshot of the four ghost-mode switches plus `markReadAfterSend`.
///
/// Every network/sending decision in the client should be made through this
/// value object instead of reading `AyuSettings` directly. That keeps ghost
/// logic testable and prevents accidental reads of mutable global state.
public struct AyuGhostPolicy: Equatable, Sendable {
    public var sendReadPackets: Bool
    public var sendOnlinePackets: Bool
    public var sendUploadProgress: Bool
    public var sendOfflinePacketAfterOnline: Bool
    public var markReadAfterSend: Bool

    public init(
        sendReadPackets: Bool = true,
        sendOnlinePackets: Bool = true,
        sendUploadProgress: Bool = true,
        sendOfflinePacketAfterOnline: Bool = false,
        markReadAfterSend: Bool = true
    ) {
        self.sendReadPackets = sendReadPackets
        self.sendOnlinePackets = sendOnlinePackets
        self.sendUploadProgress = sendUploadProgress
        self.sendOfflinePacketAfterOnline = sendOfflinePacketAfterOnline
        self.markReadAfterSend = markReadAfterSend
    }

    public init(settings: AyuSettings) {
        self.init(
            sendReadPackets: settings.sendReadPackets,
            sendOnlinePackets: settings.sendOnlinePackets,
            sendUploadProgress: settings.sendUploadProgress,
            sendOfflinePacketAfterOnline: settings.sendOfflinePacketAfterOnline,
            markReadAfterSend: settings.markReadAfterSend
        )
    }

    /// Mirrors `AyuConfig.isGhostModeActive()`: all four flags must be set.
    public var isGhostModeActive: Bool {
        !sendReadPackets
            && !sendOnlinePackets
            && !sendUploadProgress
            && sendOfflinePacketAfterOnline
    }

    /// Whether a read receipt / `messages.readHistory` packet may be sent.
    ///
    /// - Parameter allowTemporaryOverride: Pass `true` inside an explicit
    ///   "mark read on server" action (the equivalent of Android's
    ///   `AyuState.setAllowReadPacket(true)`), so ghost mode does not block it.
    public func shouldSendReadPackets(allowTemporaryOverride: Bool = false) -> Bool {
        allowTemporaryOverride || sendReadPackets
    }

    /// Whether `account.updateStatus(offline: false)` may be sent.
    public func shouldSendOnlinePackets() -> Bool {
        sendOnlinePackets
    }

    /// Whether `messages.setTyping` / upload progress updates may be sent.
    public func shouldSendUploadProgress() -> Bool {
        sendUploadProgress
    }

    /// Whether an offline status packet should be sent after the account was
    /// shown as online. Only meaningful in ghost mode.
    public func shouldSendOfflinePacketAfterOnline() -> Bool {
        sendOfflinePacketAfterOnline
    }

    /// Whether a message should be marked read locally after it is sent.
    public func shouldMarkReadAfterSend() -> Bool {
        markReadAfterSend
    }

    /// Whether typing / recording / story-view updates should be suppressed.
    /// These are covered by the online/upload switches on Android.
    public func shouldSendPresenceUpdates() -> Bool {
        sendOnlinePackets && sendUploadProgress
    }
}

/// Stateful wrapper around `AyuSettings` that adds the temporary read-packet
/// override used by `AyuGhostUtils.markReadOnServer`.
public final class AyuGhostModeController {
    private let settings: AyuSettings
    private let lock = NSLock()
    private var temporaryReadAllowance = 0

    public init(settings: AyuSettings) {
        self.settings = settings
        self.lock.name = "com.radolyn.ayugram.ghost"
    }

    /// Current policy snapshot.
    public var policy: AyuGhostPolicy {
        AyuGhostPolicy(settings: settings)
    }

    public var isGhostModeActive: Bool {
        policy.isGhostModeActive
    }

    public func setGhostMode(_ enabled: Bool) {
        settings.setGhostMode(enabled)
    }

    public func toggleGhostMode() {
        settings.toggleGhostMode()
    }

    /// Executes `body` with read packets temporarily allowed, even in ghost
    /// mode. The allowance is reference-counted and restored afterwards.
    public func withTemporaryReadAllowance<T>(_ body: () throws -> T) rethrows -> T {
        lock.lock()
        temporaryReadAllowance += 1
        lock.unlock()
        defer {
            lock.lock()
            temporaryReadAllowance = max(0, temporaryReadAllowance - 1)
            lock.unlock()
        }
        return try body()
    }

    public func shouldSendReadPackets() -> Bool {
        lock.lock()
        let allowance = temporaryReadAllowance
        lock.unlock()
        return policy.shouldSendReadPackets(allowTemporaryOverride: allowance > 0)
    }

    public func shouldSendOnlinePackets() -> Bool {
        policy.shouldSendOnlinePackets()
    }

    public func shouldSendUploadProgress() -> Bool {
        policy.shouldSendUploadProgress()
    }

    public func shouldSendOfflinePacketAfterOnline() -> Bool {
        policy.shouldSendOfflinePacketAfterOnline()
    }

    public func shouldMarkReadAfterSend() -> Bool {
        policy.shouldMarkReadAfterSend()
    }

    public func shouldSendPresenceUpdates() -> Bool {
        policy.shouldSendPresenceUpdates()
    }
}
