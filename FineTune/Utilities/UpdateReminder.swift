// FineTune/Utilities/UpdateReminder.swift
import Foundation
import Sparkle
import UserNotifications

/// Announces updates found by a scheduled check. In a menu bar app Sparkle would open its
/// window behind the others, so the window waits until the user asks for it.
@MainActor
final class UpdateReminder: NSObject, SPUStandardUserDriverDelegate, SPUUpdaterDelegate {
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

    func updateFound(version: String, inBackground: Bool) {
        onChange(version)
        guard inBackground else { return }
        post(
            Self.notificationID,
            String(localized: "Update Available"),
            String(localized: "Version \(version). Click to see what's new.")
        )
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
        updateFound(version: update.displayVersionString, inBackground: !handleShowingUpdate)
    }

    func standardUserDriverDidReceiveUserAttention(forUpdate update: SUAppcastItem) {
        withdraw(Self.notificationID)
    }

    func standardUserDriverWillFinishUpdateSession() {
        withdraw(Self.notificationID)
    }

    // MARK: - SPUUpdaterDelegate

    /// "Remind Me Later" keeps the update marked, "Skip This Version" does not.
    func updater(
        _ updater: SPUUpdater,
        userDidMake choice: SPUUserUpdateChoice,
        forUpdate updateItem: SUAppcastItem,
        state: SPUUserUpdateState
    ) {
        userChose(choice)
    }

    func userChose(_ choice: SPUUserUpdateChoice) {
        if choice == .skip { onChange(nil) }
    }

    func updaterDidNotFindUpdate(_ updater: SPUUpdater) {
        onChange(nil)
    }
}
