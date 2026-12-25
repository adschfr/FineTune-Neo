// FineTune/Utilities/UpdateReminder.swift
import Foundation
import Sparkle
import UserNotifications

/// Announces updates found by a scheduled check. In a menu bar app Sparkle would open its
/// window behind the others, so the window waits until the user asks for it.
@MainActor
final class UpdateReminder: NSObject, SPUStandardUserDriverDelegate {
    nonisolated static let notificationID = "update-available"

    var onChange: (String?) -> Void = { _ in }

    private let post: DeviceChangeNotifier.Post
    private let withdraw: @MainActor (String) -> Void

    init(
        post: @escaping DeviceChangeNotifier.Post = DeviceChangeNotifier.postToNotificationCenter,
        withdraw: @escaping @MainActor (String) -> Void = {
            UNUserNotificationCenter.current().removeDeliveredNotifications(withIdentifiers: [$0])
        }
    ) {
        self.post = post
        self.withdraw = withdraw
    }

    func updateFound(version: String) {
        onChange(version)
        post(Self.notificationID, "Update Available", "Version \(version). Click to see what's new.")
    }

    // MARK: - SPUStandardUserDriverDelegate

    var supportsGentleScheduledUpdateReminders: Bool { true }

    /// Right after launch Sparkle brings its window to the front itself.
    func standardUserDriverShouldHandleShowingScheduledUpdate(
        _ update: SUAppcastItem,
        andInImmediateFocus immediateFocus: Bool
    ) -> Bool {
        immediateFocus
    }

    func standardUserDriverWillHandleShowingUpdate(
        _ handleShowingUpdate: Bool,
        forUpdate update: SUAppcastItem,
        state: SPUUserUpdateState
    ) {
        guard !handleShowingUpdate else { return }
        updateFound(version: update.displayVersionString)
    }

    func standardUserDriverDidReceiveUserAttention(forUpdate update: SUAppcastItem) {
        withdraw(Self.notificationID)
    }

    func standardUserDriverWillFinishUpdateSession() {
        withdraw(Self.notificationID)
        onChange(nil)
    }
}
