// FineTune/Audio/Engine/DeviceChangeNotifier.swift
import Foundation
import os
import UserNotifications

/// Posts the notifications about outputs. When the default output disconnects, macOS also
/// reports a new default, about 0.5 s apart in either order. Only the disconnect is shown then.
@MainActor
final class DeviceChangeNotifier {
    typealias Post = @MainActor (_ identifier: String, _ title: String, _ body: String) -> Void

    private let post: Post
    private let window: Duration
    private var pendingDefaultChange: (previousUID: String?, appCount: Int, task: Task<Void, Never>)?
    private var lastDisconnect: (uid: String, time: ContinuousClock.Instant)?

    init(window: Duration = .seconds(1), post: @escaping Post = DeviceChangeNotifier.postToNotificationCenter) {
        self.window = window
        self.post = post
    }

    func defaultChanged(from previousUID: String?, to deviceName: String, appCount: Int) {
        let now = ContinuousClock.now
        if let last = lastDisconnect, last.uid == previousUID, now - last.time < window {
            lastDisconnect = nil
            return
        }
        pendingDefaultChange?.task.cancel()
        let task = Task { [weak self, window] in
            try? await Task.sleep(for: window)
            guard !Task.isCancelled, let self else { return }
            self.pendingDefaultChange = nil
            self.post(
                "default-device-changed",
                "Default Audio Device Changed",
                "\(Self.apps(appCount)) switched to \"\(deviceName)\""
            )
        }
        pendingDefaultChange = (previousUID, appCount, task)
    }

    /// The apps may already have moved when their previous default disappears.
    func disconnected(_ deviceName: String, uid: String, fallbackName: String, appCount: Int) {
        let now = ContinuousClock.now
        var count = appCount
        // Pending until its notification is posted, so within the window.
        if let pending = pendingDefaultChange, pending.previousUID == uid {
            pending.task.cancel()
            pendingDefaultChange = nil
            if count == 0 { count = pending.appCount }
        } else if count > 0 {
            lastDisconnect = (uid, now)
        }
        guard count > 0 else { return }
        post(
            "device-disconnect-\(deviceName)",
            "Audio Device Disconnected",
            "\"\(deviceName)\" disconnected. \(Self.apps(count)) switched to \(fallbackName)"
        )
    }

    func reconnected(_ deviceName: String, appCount: Int) {
        post(
            "device-reconnect-\(deviceName)",
            "Audio Device Reconnected",
            "\"\(deviceName)\" is back. \(Self.apps(appCount)) switched back."
        )
    }

    private static func apps(_ count: Int) -> String {
        count == 1 ? "1 app" : "\(count) apps"
    }

    nonisolated private static let logger = Logger(
        subsystem: Bundle.main.bundleIdentifier ?? "com.finetuneapp.FineTune",
        category: "DeviceChangeNotifier"
    )

    static func postToNotificationCenter(identifier: String, title: String, body: String) {
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = nil
        let request = UNNotificationRequest(identifier: identifier, content: content, trigger: nil)
        UNUserNotificationCenter.current().add(request) { error in
            if let error {
                logger.error("Failed to show notification: \(error.localizedDescription)")
            }
        }
    }
}
