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
    private var pendingDefaultChange: Task<Void, Never>?
    private var pendingAppCount = 0
    private var lastDisconnect: ContinuousClock.Instant?

    init(window: Duration = .seconds(1), post: @escaping Post = DeviceChangeNotifier.postToNotificationCenter) {
        self.window = window
        self.post = post
    }

    func defaultChanged(to deviceName: String, appCount: Int) {
        if let lastDisconnect, ContinuousClock.now - lastDisconnect < window { return }
        pendingDefaultChange?.cancel()
        pendingAppCount = appCount
        pendingDefaultChange = Task { [weak self, window] in
            try? await Task.sleep(for: window)
            guard !Task.isCancelled, let self else { return }
            self.pendingDefaultChange = nil
            self.post(
                "default-device-changed",
                "Default Audio Device Changed",
                "\(Self.apps(appCount)) switched to \"\(deviceName)\""
            )
        }
    }

    /// `appCount` is 0 when the apps already moved with the default change. That change, if
    /// still pending, is shown as this disconnect.
    func disconnected(_ deviceName: String, fallbackName: String, appCount: Int) {
        let count = appCount > 0 ? appCount : (pendingDefaultChange == nil ? 0 : pendingAppCount)
        pendingDefaultChange?.cancel()
        pendingDefaultChange = nil
        guard count > 0 else { return }
        lastDisconnect = .now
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
