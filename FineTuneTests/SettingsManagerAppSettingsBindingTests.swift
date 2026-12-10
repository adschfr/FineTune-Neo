// FineTuneTests/SettingsManagerAppSettingsBindingTests.swift
import Foundation
import ServiceManagement
import Testing
@testable import FineTune

@MainActor
@Suite("SettingsManager.appSettings — direct binding setter")
struct SettingsManagerAppSettingsBindingTests {

    @Test("Direct assignment to appSettings persists the new value")
    func directAssignmentPersists() async {
        let manager = SettingsManager(directory: Self.makeTempDirectory())
        var newSettings = manager.appSettings
        newSettings.defaultNewAppVolume = 0.42
        newSettings.lockInputDevice = true

        manager.appSettings = newSettings

        #expect(manager.appSettings.defaultNewAppVolume == 0.42)
        #expect(manager.appSettings.lockInputDevice == true)
    }

    @Test("Direct assignment forwards launch-at-login change to the login item")
    func directAssignmentForwardsLaunchAtLogin() async {
        let loginItem = RecordingLaunchAtLogin()
        let manager = SettingsManager(directory: Self.makeTempDirectory(), launchAtLogin: loginItem)
        var newSettings = manager.appSettings
        newSettings.launchAtLogin = true

        manager.appSettings = newSettings
        #expect(manager.appSettings.launchAtLogin == true)
        #expect(loginItem.calls == [.register])

        newSettings.launchAtLogin = false
        manager.appSettings = newSettings
        #expect(loginItem.calls == [.register, .unregister])
    }

    @Test("Direct assignment is equivalent to updateAppSettings for the same input")
    func directAssignmentEquivalentToUpdate() async {
        let managerA = SettingsManager(directory: Self.makeTempDirectory())
        let managerB = SettingsManager(directory: Self.makeTempDirectory())

        var modified = managerA.appSettings
        modified.defaultNewAppVolume = 0.7
        modified.mediaKeyControlEnabled = true
        modified.showDeviceDisconnectAlerts = false

        managerA.appSettings = modified
        managerB.updateAppSettings(modified)

        #expect(managerA.appSettings == managerB.appSettings)
    }

    @Test("Reset unregisters the login item")
    func resetUnregistersLoginItem() async {
        let loginItem = RecordingLaunchAtLogin()
        let manager = SettingsManager(directory: Self.makeTempDirectory(), launchAtLogin: loginItem)

        manager.resetAllSettings()

        #expect(loginItem.calls == [.unregister])
    }

    @Test("Launch: a stored on registers once for an app that the system does not know")
    func launchRegistersMissingLoginItemOnce() async {
        let directory = Self.makeTempDirectory()
        Self.storeLaunchAtLogin(true, checked: false, in: directory)
        let first = RecordingLaunchAtLogin(status: .notRegistered)
        let manager = SettingsManager(directory: directory, launchAtLogin: first)
        #expect(first.calls == [.register])
        #expect(manager.appSettings.launchAtLogin == true)

        // Later the user removed the item in System Settings.
        Self.storeLaunchAtLogin(true, checked: true, in: directory)
        let later = RecordingLaunchAtLogin(status: .notRegistered)
        let relaunched = SettingsManager(directory: directory, launchAtLogin: later)
        #expect(later.calls.isEmpty)
        #expect(relaunched.appSettings.launchAtLogin == false)
    }

    @Test("Launch: an enabled or blocked item sets the switch")
    func launchTakesSystemState() async {
        let directory = Self.makeTempDirectory()
        Self.storeLaunchAtLogin(true, checked: false, in: directory)
        let blocked = RecordingLaunchAtLogin(status: .requiresApproval)
        let off = SettingsManager(directory: directory, launchAtLogin: blocked)
        #expect(blocked.calls.isEmpty)
        #expect(off.appSettings.launchAtLogin == false)

        let enabled = RecordingLaunchAtLogin(status: .enabled)
        let on = SettingsManager(directory: Self.makeTempDirectory(), launchAtLogin: enabled)
        #expect(enabled.calls.isEmpty)
        #expect(on.appSettings.launchAtLogin == true)
    }

    @Test("Launch: a stored on does not register while the original FineTune is installed")
    func launchLeavesLoginItemToInstalledOriginal() async {
        let directory = Self.makeTempDirectory()
        Self.storeLaunchAtLogin(true, checked: false, in: directory)
        let loginItem = RecordingLaunchAtLogin(status: .notRegistered, originalIsInstalled: true)
        let manager = SettingsManager(directory: directory, launchAtLogin: loginItem)
        #expect(loginItem.calls.isEmpty)
        #expect(manager.appSettings.launchAtLogin == false)
    }

    private static func storeLaunchAtLogin(_ value: Bool, checked: Bool, in directory: URL) {
        let json = #"{"appSettings":{"launchAtLogin":\#(value)},"launchAtLoginChecked":\#(checked)}"#
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try? Data(json.utf8).write(to: directory.appendingPathComponent("settings.json"))
    }

    private static func makeTempDirectory() -> URL {
        FileManager.default.temporaryDirectory.appendingPathComponent("FineTuneTests-\(UUID().uuidString)")
    }
}

@MainActor
final class RecordingLaunchAtLogin: LaunchAtLoginControlling {
    enum Call: Equatable { case register, unregister }
    private(set) var calls: [Call] = []
    let status: SMAppService.Status
    let originalIsInstalled: Bool

    init(status: SMAppService.Status = .notRegistered, originalIsInstalled: Bool = false) {
        self.status = status
        self.originalIsInstalled = originalIsInstalled
    }

    func register() throws { calls.append(.register) }
    func unregister() throws { calls.append(.unregister) }
}
