// FineTuneTests/DeviceCustomNameTests.swift
import AudioToolbox
import Foundation
import SwiftUI
import Testing
@testable import FineTune

@Suite("DeviceCustomName — what gets stored")
struct DeviceCustomNameNormalizationTests {

    @Test("Surrounding whitespace is dropped")
    func trims() {
        #expect(DeviceCustomName.normalized("  Living Room TV \n", systemName: "TV Audio") == "Living Room TV")
    }

    @Test("An empty or blank entry goes back to the Core Audio name")
    func emptyResets() {
        #expect(DeviceCustomName.normalized("", systemName: "TV Audio") == nil)
        #expect(DeviceCustomName.normalized("   ", systemName: "TV Audio") == nil)
    }

    @Test("Typing the Core Audio name stores nothing")
    func sameAsSystemNameResets() {
        #expect(DeviceCustomName.normalized("TV Audio", systemName: "TV Audio") == nil)
        #expect(DeviceCustomName.normalized(" TV Audio ", systemName: "TV Audio") == nil)
        #expect(DeviceCustomName.normalized("TV Audio", systemName: "TV Audio ") == nil)
    }

    @Test("Line breaks and control characters become single spaces")
    func oneLine() {
        #expect(DeviceCustomName.normalized("Living\nRoom\r\n\tTV\u{07}", systemName: "TV Audio") == "Living Room TV")
        #expect(DeviceCustomName.normalized("Living   Room", systemName: "TV Audio") == "Living Room")
        #expect(DeviceCustomName.normalized("\n\u{1B}\t", systemName: "TV Audio") == nil)
    }

    @Test("A long entry is cut to the maximum length, without a trailing space")
    func lengthLimit() {
        let long = String(repeating: "a", count: 200)
        #expect(DeviceCustomName.normalized(long, systemName: "TV Audio")?.count == DeviceCustomName.maxLength)

        let cutAtSpace = String(repeating: "a", count: DeviceCustomName.maxLength - 1) + " tail"
        #expect(DeviceCustomName.normalized(cutAtSpace, systemName: "TV Audio")?.count == DeviceCustomName.maxLength - 1)
    }

    @Test("An emoji made of joined parts stays whole")
    func keepsJoinedEmoji() {
        let name = "TV \u{1F468}\u{200D}\u{1F469}\u{200D}\u{1F467}"
        #expect(DeviceCustomName.normalized(name, systemName: "TV Audio") == name)
    }

    @Test("An entry of only invisible characters goes back to the Core Audio name")
    func invisibleOnly() {
        #expect(DeviceCustomName.normalized("\u{200D}\u{FEFF}\u{202E}", systemName: "TV Audio") == nil)
        #expect(DeviceCustomName.normalized("\u{200B} \u{2060}", systemName: "TV Audio") == nil)
    }
}

@Suite("AudioDevice — custom name")
struct AudioDeviceCustomNameTests {
    private func device(id: AudioDeviceID = 1, customName: String? = nil) -> AudioDevice {
        AudioDevice(id: id, uid: "uid-tv", name: "TV Audio", icon: nil, supportsAutoEQ: false, customName: customName)
    }

    @Test("Without a custom name both names are the Core Audio name")
    func defaultName() {
        #expect(device().name == "TV Audio")
        #expect(device().systemName == "TV Audio")
    }

    @Test("A custom name is shown, the Core Audio name stays available")
    func customNameShown() {
        let renamed = device(customName: "Living Room TV")
        #expect(renamed.name == "Living Room TV")
        #expect(renamed.systemName == "TV Audio")
    }

    @Test("A rename or a new device ID makes the device unequal, so lists notice it; the hash stays the UID")
    func equality() {
        let renamed = device(customName: "Living Room TV")
        #expect(device() != renamed)
        #expect(device().hashValue == renamed.hashValue)
        #expect(device(id: 1) != device(id: 2))
    }
}

@Suite("SettingsManager — deviceCustomNames")
@MainActor
struct DeviceCustomNameSettingsTests {
    private func makeDirectory() -> URL {
        FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    }

    @Test("Set, replace and clear a name")
    func setAndClear() {
        let manager = SettingsManager(directory: makeDirectory())
        #expect(manager.getDeviceCustomName(for: "uid-tv") == nil)

        manager.setDeviceCustomName(for: "uid-tv", to: "Living Room TV")
        manager.setDeviceCustomName(for: "uid-dac", to: "Desk Speakers")
        #expect(manager.deviceCustomNames == ["uid-tv": "Living Room TV", "uid-dac": "Desk Speakers"])

        manager.setDeviceCustomName(for: "uid-tv", to: "Bedroom TV")
        #expect(manager.getDeviceCustomName(for: "uid-tv") == "Bedroom TV")

        manager.setDeviceCustomName(for: "uid-tv", to: nil)
        #expect(manager.getDeviceCustomName(for: "uid-tv") == nil)
        #expect(manager.getDeviceCustomName(for: "uid-dac") == "Desk Speakers")
    }

    @Test("A name is still there after the settings are loaded again")
    func survivesReload() {
        let directory = makeDirectory()
        let manager = SettingsManager(directory: directory)
        manager.setDeviceCustomName(for: "uid-tv", to: "Living Room TV")
        manager.flushSync()

        let reloaded = SettingsManager(directory: directory)
        #expect(reloaded.getDeviceCustomName(for: "uid-tv") == "Living Room TV")
    }

    @Test("Settings written before the feature decode to no names")
    func missingKeyDecodesEmpty() throws {
        let decoded = try JSONDecoder().decode(SettingsManager.Settings.self, from: Data("{}".utf8))
        #expect(decoded.deviceCustomNames.isEmpty)
    }

    @Test("A rename leaves priority, hidden devices and routing as they were")
    func renameTouchesNothingElse() {
        let manager = SettingsManager(directory: makeDirectory())
        manager.setDevicePriorityOrder(["uid-tv", "uid-dac"])
        manager.hideOutputDevice(uid: "uid-dac")
        manager.setDeviceRouting(for: "com.example.player", deviceUID: "uid-tv")

        manager.setDeviceCustomName(for: "uid-tv", to: "Living Room TV")
        manager.setDeviceCustomName(for: "uid-dac", to: "Desk Speakers")

        #expect(manager.devicePriorityOrder == ["uid-tv", "uid-dac"])
        #expect(manager.hiddenOutputDeviceUIDs == ["uid-dac"])
        #expect(manager.getDeviceRouting(for: "com.example.player") == "uid-tv")
    }

    @Test("resetAllSettings clears the names")
    func resetClears() {
        let manager = SettingsManager(directory: makeDirectory())
        manager.setDeviceCustomName(for: "uid-tv", to: "Living Room TV")
        manager.resetAllSettings()
        #expect(manager.deviceCustomNames.isEmpty)
    }
}

@Suite("Device switcher settings — custom names")
@MainActor
struct DeviceSwitcherSettingsCustomNameTests {

    @Test("A left-out device that is not connected is listed under its custom name")
    func absentDeviceUsesCustomName() {
        typealias Section = DeviceSwitcherSettingsSection<EmptyView>
        let entries = Section.entries(
            connected: [],
            excluded: ["uid-tv": "TV Audio", "uid-dac": "USB DAC"],
            customNames: ["uid-tv": "Living Room TV"]
        )
        #expect(entries.map(\.name) == ["Living Room TV", "USB DAC"])
    }

    @Test("What is stored for a left-out device is its Core Audio name")
    func entriesCarrySystemName() {
        typealias Section = DeviceSwitcherSettingsSection<EmptyView>
        let renamed = AudioDevice(
            id: 1, uid: "uid-tv", name: "TV Audio", icon: nil, supportsAutoEQ: false, customName: "Living Room TV"
        )
        let entries = Section.entries(
            connected: [renamed],
            excluded: ["uid-dac": "USB DAC"],
            customNames: ["uid-tv": "Living Room TV", "uid-dac": "Desk Speakers"]
        )
        #expect(entries.map(\.name) == ["Living Room TV", "Desk Speakers"])
        #expect(entries.map(\.systemName) == ["TV Audio", "USB DAC"])
    }
}

@Suite("AudioDeviceMonitor — custom names")
@MainActor
struct AudioDeviceMonitorCustomNameTests {

    /// Reads this machine's device list. It asks for no permission and creates no tap.
    @Test("Applying a rename reports no device as connected or disconnected")
    func renameFiresNoCallbacks() {
        let monitor = AudioDeviceMonitor()
        defer { monitor.stop() }
        var events = 0
        monitor.onDeviceConnected = { _, _ in events += 1 }
        monitor.onDeviceDisconnected = { _, _ in events += 1 }
        monitor.onInputDeviceConnected = { _, _ in events += 1 }
        monitor.onInputDeviceDisconnected = { _, _ in events += 1 }

        // The first read reports every device as new.
        monitor.customNamesChanged()
        let before = monitor.outputDevices
        events = 0

        let renamedUID = before.first?.uid
        monitor.customName = { $0 == renamedUID ? "Living Room TV" : nil }
        monitor.customNamesChanged()

        #expect(events == 0)
        #expect(Set(monitor.outputDevices.map(\.uid)) == Set(before.map(\.uid)))
        if let renamedUID, let original = before.first {
            let renamed = monitor.device(for: renamedUID)
            #expect(renamed?.name == "Living Room TV")
            #expect(renamed?.systemName == original.systemName)
        }
    }
}
