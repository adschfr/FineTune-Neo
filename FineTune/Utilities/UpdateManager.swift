// FineTune/Utilities/UpdateManager.swift
import Foundation
import Combine
import Sparkle
import os

/// Manages app updates via Sparkle
@MainActor
final class UpdateManager: NSObject, ObservableObject {
    /// The version of an update found in the background, until the user has dealt with it.
    @Published private(set) var availableVersion: String?

    private let reminder: UpdateReminder
    private let updaterController: SPUStandardUpdaterController
    private let logger = Logger(subsystem: Bundle.main.bundleIdentifier ?? "com.finetuneapp.FineTune", category: "UpdateManager")

    override init() {
        // Create the updater controller without auto-starting (prevents popup on launch)
        let reminder = UpdateReminder()
        self.reminder = reminder
        updaterController = SPUStandardUpdaterController(
            startingUpdater: false,
            updaterDelegate: nil,
            userDriverDelegate: reminder
        )
        super.init()
        reminder.onChange = { [weak self] in self?.availableVersion = $0 }

        // FineTune Neo has a feed and a signing key of its own (Info.plist), so an update
        // can only ever be a FineTune Neo release. Whether it checks on its own is the
        // user's choice: Sparkle asks once, on the second launch, and the switch is under
        // Settings → Updates.
        do {
            try updaterController.updater.start()
        } catch {
            logger.error("Could not start the updater: \(error.localizedDescription, privacy: .public)")
        }
    }

    /// Check for updates manually. Brings an update that was already found to the front.
    func checkForUpdates() {
        updaterController.checkForUpdates(nil)
    }

    /// Whether automatic update checks are enabled
    var automaticallyChecksForUpdates: Bool {
        get { updaterController.updater.automaticallyChecksForUpdates }
        set { updaterController.updater.automaticallyChecksForUpdates = newValue }
    }

    /// Last update check date
    var lastUpdateCheckDate: Date? {
        updaterController.updater.lastUpdateCheckDate
    }
}
