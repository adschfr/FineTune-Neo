// FineTuneTests/SettingsManagerTests.swift
// Tests for SettingsManager.Settings JSON round-trip, merge algorithm, and pruning.
// Uses temp directories — no real settings files affected.

import Testing
import Foundation
@testable import FineTune

// MARK: - Settings JSON Round-Trip

@Suite("SettingsManager.Settings — JSON serialization")
@MainActor
struct SettingsJSONTests {

    @Test("Default Settings encodes and decodes to equal value")
    func defaultRoundTrip() throws {
        let original = SettingsManager.Settings()
        let data = try JSONEncoder().encode(original)
        let decoded = try JSONDecoder().decode(SettingsManager.Settings.self, from: data)
        #expect(decoded.version == original.version)
        #expect(decoded.appVolumes == original.appVolumes)
        #expect(decoded.appMutes == original.appMutes)
        #expect(decoded.systemSoundsFollowsDefault == original.systemSoundsFollowsDefault)
    }

    @Test("Populated Settings round-trips all fields")
    func populatedRoundTrip() throws {
        var original = SettingsManager.Settings()
        original.appVolumes = ["com.test.app": 0.5]
        original.appMutes = ["com.test.app": true]
        original.appBoosts = ["com.test.app": 2.0]
        original.appDeviceRouting = ["com.test.app": "device-uid-123"]
        original.pinnedApps = Set(["com.test.app"])
        original.outputDevicePriority = ["uid-a", "uid-b", "uid-c"]
        original.ddcVolumes = ["monitor-1": 75]
        original.ddcMuteStates = ["monitor-1": false]
        original.autoEQPreampEnabled = false
        original.hiddenOutputDeviceUIDs = ["uid-hidden-out-1", "uid-hidden-out-2"]
        original.hiddenInputDeviceUIDs = ["uid-hidden-in-1"]
        original.deviceIconOverrides = ["uid-a": "airpodsmax", "uid-b": "gamecontroller.fill"]

        let data = try JSONEncoder().encode(original)
        let decoded = try JSONDecoder().decode(SettingsManager.Settings.self, from: data)

        #expect(decoded.appVolumes == original.appVolumes)
        #expect(decoded.appMutes == original.appMutes)
        #expect(decoded.appBoosts == original.appBoosts)
        #expect(decoded.appDeviceRouting == original.appDeviceRouting)
        #expect(decoded.pinnedApps == original.pinnedApps)
        #expect(decoded.outputDevicePriority == original.outputDevicePriority)
        #expect(decoded.ddcVolumes == original.ddcVolumes)
        #expect(decoded.ddcMuteStates == original.ddcMuteStates)
        #expect(decoded.autoEQPreampEnabled == false)
        #expect(decoded.hiddenOutputDeviceUIDs == original.hiddenOutputDeviceUIDs)
        #expect(decoded.hiddenInputDeviceUIDs == original.hiddenInputDeviceUIDs)
        #expect(decoded.deviceIconOverrides == original.deviceIconOverrides)
    }

    @Test("Decoding empty JSON produces valid defaults")
    func emptyJSONDefaults() throws {
        let json = "{}"
        let data = Data(json.utf8)
        let decoded = try JSONDecoder().decode(SettingsManager.Settings.self, from: data)
        #expect(decoded.version == 9)
        #expect(decoded.appVolumes.isEmpty)
        #expect(decoded.appMutes.isEmpty)
        #expect(decoded.systemSoundsFollowsDefault == true)
        #expect(decoded.autoEQPreampEnabled == true)
        #expect(decoded.hiddenOutputDeviceUIDs.isEmpty)
        #expect(decoded.hiddenInputDeviceUIDs.isEmpty)
        #expect(decoded.deviceIconOverrides.isEmpty)
    }

    @Test("Decoding with extra unknown keys is tolerated")
    func unknownKeysIgnored() throws {
        let json = """
        {"version": 9, "unknownField": "hello", "anotherNew": 42}
        """
        let data = Data(json.utf8)
        let decoded = try JSONDecoder().decode(SettingsManager.Settings.self, from: data)
        #expect(decoded.version == 9)
    }

    @Test("Volume values above 1.0 are clamped to 1.0 on decode")
    func volumeClampedAboveOne() throws {
        let json = """
        {"appVolumes": {"com.test.app": 1.5, "com.other.app": 0.8}}
        """
        let data = Data(json.utf8)
        let decoded = try JSONDecoder().decode(SettingsManager.Settings.self, from: data)
        #expect(decoded.appVolumes["com.test.app"] == 1.0)
        #expect(decoded.appVolumes["com.other.app"] == 0.8)
    }

    @Test("Negative volume values are filtered out on decode")
    func negativeVolumesFiltered() throws {
        let json = """
        {"appVolumes": {"com.test.app": -0.5, "com.good.app": 0.7}}
        """
        let data = Data(json.utf8)
        let decoded = try JSONDecoder().decode(SettingsManager.Settings.self, from: data)
        #expect(decoded.appVolumes["com.test.app"] == nil, "Negative volume should be filtered out")
        #expect(decoded.appVolumes["com.good.app"] == 0.7)
    }

    @Test("Non-finite volume values cannot be encoded to JSON")
    func nonFiniteVolumesCannotEncode() throws {
        // JSON spec does not support NaN or Infinity.
        // JSONEncoder throws when encountering non-finite floats.
        // This verifies the boundary: production code's filter on decode handles
        // finite-but-invalid values (negative, >1.0); non-finite values are
        // prevented at the encoding layer.
        var settings = SettingsManager.Settings()
        settings.appVolumes["inf_app"] = Float.infinity

        #expect(throws: EncodingError.self) {
            _ = try JSONEncoder().encode(settings)
        }
    }

    @Test("Invalid defaultNewAppVolume is reset to 1.0 on decode")
    func invalidDefaultVolumeReset() throws {
        // AppSettings uses auto-synthesized Codable — all keys required.
        // MenuBarIconStyle raw value is capitalized ("Default", not "default").
        let json = """
        {"appSettings": {"launchAtLogin": false, "menuBarIconStyle": "Default", "defaultNewAppVolume": -5.0, "lockInputDevice": true, "showDeviceDisconnectAlerts": true}}
        """
        let data = Data(json.utf8)
        let decoded = try JSONDecoder().decode(SettingsManager.Settings.self, from: data)
        #expect(decoded.appSettings.defaultNewAppVolume == 1.0,
                "Negative defaultNewAppVolume should be reset to 1.0")
    }
}

// MARK: - mergePriorityOrder

@Suite("SettingsManager — mergePriorityOrder algorithm")
@MainActor
struct MergePriorityOrderTests {

    @Test("No disconnected devices: returns connectedOrder as-is")
    func noDisconnected() {
        let old = ["A", "B", "C"]
        let connected = ["C", "A", "B"] // user reordered
        let result = SettingsManager.mergePriorityOrder(oldPriority: old, connectedOrder: connected)
        #expect(result == ["C", "A", "B"])
    }

    @Test("Disconnected device anchored between two connected devices")
    func disconnectedBetween() {
        let old = ["A", "D", "B"] // D is disconnected (not in connectedOrder)
        let connected = ["A", "B"]
        let result = SettingsManager.mergePriorityOrder(oldPriority: old, connectedOrder: connected)
        // D was after A in old, so anchored to A. Result: A, D, B
        #expect(result == ["A", "D", "B"])
    }

    @Test("Disconnected device at the beginning (no preceding connected device)")
    func disconnectedAtStart() {
        let old = ["D", "A", "B"] // D is disconnected, before all connected
        let connected = ["A", "B"]
        let result = SettingsManager.mergePriorityOrder(oldPriority: old, connectedOrder: connected)
        // D has nil anchor → inserted at front
        #expect(result == ["D", "A", "B"])
    }

    @Test("Multiple disconnected devices with same anchor")
    func multipleDisconnectedSameAnchor() {
        let old = ["A", "D1", "D2", "B"]
        let connected = ["A", "B"]
        let result = SettingsManager.mergePriorityOrder(oldPriority: old, connectedOrder: connected)
        #expect(result == ["A", "D1", "D2", "B"])
    }

    @Test("All devices disconnected: returns disconnected in old order")
    func allDisconnected() {
        let old = ["A", "B", "C"]
        let connected: [String] = []
        let result = SettingsManager.mergePriorityOrder(oldPriority: old, connectedOrder: connected)
        // All disconnected, anchored to nil → inserted at front in order
        #expect(result == ["A", "B", "C"])
    }

    @Test("Empty old priority: returns connectedOrder")
    func emptyOldPriority() {
        let result = SettingsManager.mergePriorityOrder(oldPriority: [], connectedOrder: ["X", "Y"])
        #expect(result == ["X", "Y"])
    }

    @Test("Both empty: returns empty")
    func bothEmpty() {
        let result = SettingsManager.mergePriorityOrder(oldPriority: [], connectedOrder: [])
        #expect(result.isEmpty)
    }

    @Test("Reordering connected devices preserves disconnected anchors")
    func reorderPreservesAnchors() {
        let old = ["A", "D1", "B", "D2", "C"]
        let connected = ["C", "A", "B"] // user moved C to front
        let result = SettingsManager.mergePriorityOrder(oldPriority: old, connectedOrder: connected)
        // D1 anchored to A, D2 anchored to B
        // Result: C, A, D1, B, D2
        #expect(result == ["C", "A", "D1", "B", "D2"])
    }

    @Test("Disconnected device at end (anchored to last connected)")
    func disconnectedAtEnd() {
        let old = ["A", "B", "D"]
        let connected = ["A", "B"]
        let result = SettingsManager.mergePriorityOrder(oldPriority: old, connectedOrder: connected)
        // D anchored to B → after B
        #expect(result == ["A", "B", "D"])
    }
}

// MARK: - AppSettings Defaults

@Suite("AppSettings — Default values")
struct AppSettingsDefaultTests {

    @Test("Default AppSettings has expected values")
    func defaults() {
        let settings = AppSettings()
        #expect(settings.launchAtLogin == false)
        #expect(settings.menuBarIconStyle == .default)
        #expect(settings.defaultNewAppVolume == 1.0)
        #expect(settings.lockInputDevice == true)
        #expect(settings.showDeviceDisconnectAlerts == true)
    }

    @Test("loudnessEqualizationEnabled defaults to false")
    func loudnessEqualizationEnabledDefault() {
        let settings = AppSettings()
        #expect(settings.loudnessEqualizationEnabled == false)
    }

    @Test("loudnessEqualizationEnabled round-trips through JSON as true")
    func loudnessEqualizationEnabledRoundTrip() throws {
        var settings = AppSettings()
        settings.loudnessEqualizationEnabled = true
        let data = try JSONEncoder().encode(settings)
        let decoded = try JSONDecoder().decode(AppSettings.self, from: data)
        #expect(decoded.loudnessEqualizationEnabled == true)
    }

    @Test("Unified loudness toggle updates compensation and equalization together")
    func unifiedLoudnessToggleSetsBothFlags() {
        var settings = AppSettings()

        settings.setUnifiedLoudnessEnabled(true)
        #expect(settings.loudnessCompensationEnabled == true)
        #expect(settings.loudnessEqualizationEnabled == true)

        settings.setUnifiedLoudnessEnabled(false)
        #expect(settings.loudnessCompensationEnabled == false)
        #expect(settings.loudnessEqualizationEnabled == false)
    }

    @Test("loudnessEqualizationEnabled persists via SettingsManager")
    @MainActor
    func loudnessEqualizationEnabledPersistence() throws {
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString)
        let manager = SettingsManager(directory: tempDir)
        var newSettings = manager.appSettings
        newSettings.loudnessEqualizationEnabled = true
        manager.updateAppSettings(newSettings)
        #expect(manager.appSettings.loudnessEqualizationEnabled == true)
    }

    @Test("volumeHotkeyStep defaults to .normal")
    func volumeHotkeyStepDefault() {
        let settings = AppSettings()
        #expect(settings.volumeHotkeyStep == .normal)
    }

    @Test("volumeHUDEnabled defaults to true")
    func volumeHUDEnabledDefault() {
        let settings = AppSettings()
        #expect(settings.volumeHUDEnabled == true)
    }

    @Test("volumeHUDEnabled round-trips through JSON")
    func volumeHUDEnabledRoundTrip() throws {
        var settings = AppSettings()
        settings.volumeHUDEnabled = false
        let data = try JSONEncoder().encode(settings)
        let decoded = try JSONDecoder().decode(AppSettings.self, from: data)
        #expect(decoded.volumeHUDEnabled == false)
    }

    @Test("Missing volumeHUDEnabled key decodes to true")
    func volumeHUDEnabledMissingKeyDefault() throws {
        let json = "{}".data(using: .utf8)!
        let decoded = try JSONDecoder().decode(AppSettings.self, from: json)
        #expect(decoded.volumeHUDEnabled == true)
    }

    @Test("volumeHotkeyStep round-trips through JSON")
    func volumeHotkeyStepRoundTrip() throws {
        var settings = AppSettings()
        settings.volumeHotkeyStep = .fine
        let data = try JSONEncoder().encode(settings)
        let decoded = try JSONDecoder().decode(AppSettings.self, from: data)
        #expect(decoded.volumeHotkeyStep == .fine)
    }

    @Test("Missing volumeHotkeyStep key decodes to .normal")
    func volumeHotkeyStepMissingKeyDefault() throws {
        let json = "{}".data(using: .utf8)!
        let decoded = try JSONDecoder().decode(AppSettings.self, from: json)
        #expect(decoded.volumeHotkeyStep == .normal)
    }

}

// MARK: - Hidden Devices

@Suite("SettingsManager — hidden device UIDs")
@MainActor
struct SettingsManagerHiddenDevicesTests {

    private func makeManager() -> SettingsManager {
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString)
        return SettingsManager(directory: tempDir)
    }

    @Test("hideOutputDevice / unhideOutputDevice / isOutputDeviceHidden round-trip")
    func outputHideUnhideParity() {
        let m = makeManager()
        let uid = "uid-output-1"

        #expect(m.isOutputDeviceHidden(uid) == false)
        m.hideOutputDevice(uid: uid)
        #expect(m.isOutputDeviceHidden(uid) == true)
        #expect(m.hiddenOutputDeviceUIDs.contains(uid))
        m.unhideOutputDevice(uid: uid)
        #expect(m.isOutputDeviceHidden(uid) == false)
        #expect(m.hiddenOutputDeviceUIDs.contains(uid) == false)
    }

    @Test("hideInputDevice / unhideInputDevice / isInputDeviceHidden round-trip")
    func inputHideUnhideParity() {
        let m = makeManager()
        let uid = "uid-input-1"

        #expect(m.isInputDeviceHidden(uid) == false)
        m.hideInputDevice(uid: uid)
        #expect(m.isInputDeviceHidden(uid) == true)
        m.unhideInputDevice(uid: uid)
        #expect(m.isInputDeviceHidden(uid) == false)
    }

    @Test("toggleOutputDeviceHidden flips based on persisted state")
    func toggleOutputFlipsFromPersisted() {
        let m = makeManager()
        let uid = "uid-output-2"

        m.toggleOutputDeviceHidden(uid: uid)
        #expect(m.isOutputDeviceHidden(uid) == true)
        m.toggleOutputDeviceHidden(uid: uid)
        #expect(m.isOutputDeviceHidden(uid) == false)
    }

    @Test("toggleInputDeviceHidden flips based on persisted state")
    func toggleInputFlipsFromPersisted() {
        let m = makeManager()
        let uid = "uid-input-2"

        m.toggleInputDeviceHidden(uid: uid)
        #expect(m.isInputDeviceHidden(uid) == true)
        m.toggleInputDeviceHidden(uid: uid)
        #expect(m.isInputDeviceHidden(uid) == false)
    }

    @Test("Hidden output and input sets are independent")
    func outputAndInputSetsIndependent() {
        let m = makeManager()
        m.hideOutputDevice(uid: "shared-uid")
        #expect(m.isOutputDeviceHidden("shared-uid") == true)
        #expect(m.isInputDeviceHidden("shared-uid") == false)
    }
}

// MARK: - Device Icon Override API

@Suite("SettingsManager — deviceIconOverrides API")
@MainActor
struct DeviceIconOverrideTests {
    private func makeManager() -> SettingsManager {
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString)
        return SettingsManager(directory: tempDir)
    }

    @Test("get/set round-trip for a single UID")
    func setAndGet() {
        let manager = makeManager()
        #expect(manager.getDeviceIconOverride(for: "uid-a") == nil)

        manager.setDeviceIconOverride(for: "uid-a", to: "airpodsmax")
        #expect(manager.getDeviceIconOverride(for: "uid-a") == "airpodsmax")

        manager.setDeviceIconOverride(for: "uid-a", to: "gamecontroller.fill")
        #expect(manager.getDeviceIconOverride(for: "uid-a") == "gamecontroller.fill")
    }

    @Test("Passing nil clears the override")
    func clearOverride() {
        let manager = makeManager()
        manager.setDeviceIconOverride(for: "uid-a", to: "airpodsmax")
        #expect(manager.getDeviceIconOverride(for: "uid-a") == "airpodsmax")

        manager.setDeviceIconOverride(for: "uid-a", to: nil)
        #expect(manager.getDeviceIconOverride(for: "uid-a") == nil)
    }

    @Test("Overrides for different UIDs are independent")
    func independentPerUID() {
        let manager = makeManager()
        manager.setDeviceIconOverride(for: "uid-a", to: "airpodsmax")
        manager.setDeviceIconOverride(for: "uid-b", to: "gamecontroller.fill")

        #expect(manager.getDeviceIconOverride(for: "uid-a") == "airpodsmax")
        #expect(manager.getDeviceIconOverride(for: "uid-b") == "gamecontroller.fill")
        #expect(manager.deviceIconOverrides == ["uid-a": "airpodsmax", "uid-b": "gamecontroller.fill"])
    }

    @Test("resetAllSettings clears all overrides")
    func resetClearsOverrides() {
        let manager = makeManager()
        manager.setDeviceIconOverride(for: "uid-a", to: "airpodsmax")
        manager.setDeviceIconOverride(for: "uid-b", to: "gamecontroller.fill")

        manager.resetAllSettings()

        #expect(manager.getDeviceIconOverride(for: "uid-a") == nil)
        #expect(manager.getDeviceIconOverride(for: "uid-b") == nil)
        #expect(manager.deviceIconOverrides.isEmpty)
    }
}

// MARK: - MenuBarIconStyle

@Suite("MenuBarIconStyle — Enumeration")
struct MenuBarIconStyleTests {

    @Test("allCases has 7 styles")
    func allCasesCount() {
        #expect(MenuBarIconStyle.allCases.count == 7)
    }

    @Test("Only the Neo styles have no system symbol")
    func defaultNotSystemSymbol() {
        for style in MenuBarIconStyle.allCases {
            #expect((style.systemSymbolName == nil) == [.default, .neoWaves, .neoDevice].contains(style), "Style \(style.rawValue)")
        }
    }

    @Test("The Neo styles are read out as Neo and Neo Waves; the others by their stored name")
    func accessibilityNames() throws {
        #expect(MenuBarIconStyle.default.accessibilityName == "Neo")
        #expect(MenuBarIconStyle.default.rawValue == "Default")
        #expect(MenuBarIconStyle.neoWaves.accessibilityName == "Neo Waves")
        #expect(MenuBarIconStyle.neoDevice.accessibilityName == "Neo + Device")
        #expect(try JSONDecoder().decode(MenuBarIconStyle.self, from: Data("\"NeoDevice\"".utf8)) == .neoDevice)
        #expect(MenuBarIconStyle.speaker.accessibilityName == "Speaker")
    }

    @Test("Settings stored before Neo levels keep their look")
    func neoLevelSourceCarriesOver() throws {
        let stored = Data(#"{"menuBarIconStyle":"Default","menuBarLevelSource":"input"}"#.utf8)
        let settings = try JSONDecoder().decode(AppSettings.self, from: stored)
        #expect(settings.menuBarIconStyle == .default)
        #expect(settings.menuBarNeoLevelSource == .none)
        #expect(settings.menuBarLevelSource == .input)
        let speaker = try JSONDecoder().decode(AppSettings.self, from: Data(#"{"menuBarIconStyle":"Speaker"}"#.utf8))
        #expect(speaker.menuBarLevelSource == .output)
    }

    @Test("Neo Waves and the Neo level source survive a round-trip")
    func neoSettingsRoundTrip() throws {
        var settings = AppSettings()
        settings.menuBarIconStyle = .neoWaves
        settings.menuBarNeoLevelSource = .outputAndInput
        let decoded = try JSONDecoder().decode(AppSettings.self, from: JSONEncoder().encode(settings))
        #expect(decoded.menuBarIconStyle == .neoWaves)
        #expect(decoded.menuBarNeoLevelSource == .outputAndInput)
        #expect(decoded.menuBarLevelSource == .output)
    }

    @Test("Media keys flash the device icon only where the icon does not show the level")
    func flashRule() {
        for source in MenuBarLevelSource.allCases {
            #expect(MenuBarIconStyle.speaker.showsLevel(neoLevelSource: source))
            #expect(MenuBarIconStyle.default.showsLevel(neoLevelSource: source) == (source != .none))
            #expect(MenuBarIconStyle.neoWaves.showsLevel(neoLevelSource: source) == (source != .none))
            for style in [MenuBarIconStyle.neoDevice, .device, .waveform, .equalizer] {
                #expect(!style.showsLevel(neoLevelSource: source))
            }
        }
        // Neo + Device shows the device itself, so neither media keys nor device changes flash it.
        for style in MenuBarIconStyle.allCases {
            #expect(style.flashesDevice == (style != .neoDevice), "\(style)")
        }
    }

    @Test("A stored Default style decodes to the Neo glyph style")
    func storedDefaultDecodes() throws {
        let style = try JSONDecoder().decode(MenuBarIconStyle.self, from: Data("\"Default\"".utf8))
        #expect(style == .default)
        #expect(MenuBarIconState.baseline(style: style, volume: 0.5, muted: false) == .staticBaseline(.neo))
    }

    @Test("Round-trip through JSON Codable")
    func codableRoundTrip() throws {
        for style in MenuBarIconStyle.allCases {
            let data = try JSONEncoder().encode(style)
            let decoded = try JSONDecoder().decode(MenuBarIconStyle.self, from: data)
            #expect(decoded == style)
        }
    }
}

@MainActor
@Suite("Hidden paired Bluetooth devices")
struct SettingsManagerHiddenPairedDevicesTests {

    private func makeManager() -> SettingsManager {
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString)
        return SettingsManager(directory: tempDir)
    }

    @Test("togglePairedDeviceHidden flips the state")
    func toggleFlips() {
        let m = makeManager()
        let id = "aa-bb-cc-dd-ee-ff"

        #expect(m.isPairedDeviceHidden(id) == false)
        m.togglePairedDeviceHidden(id: id)
        #expect(m.isPairedDeviceHidden(id) == true)
        #expect(m.hiddenPairedDeviceIDs == [id])
        m.togglePairedDeviceHidden(id: id)
        #expect(m.isPairedDeviceHidden(id) == false)
        #expect(m.hiddenPairedDeviceIDs.isEmpty)
    }

    @Test("Hidden paired devices round-trip through encoding, and old settings decode empty")
    func roundTrip() throws {
        var original = SettingsManager.Settings()
        original.hiddenPairedDeviceIDs = ["aa-bb-cc-dd-ee-ff", "11-22-33-44-55-66"]
        let data = try JSONEncoder().encode(original)
        let decoded = try JSONDecoder().decode(SettingsManager.Settings.self, from: data)
        #expect(decoded.hiddenPairedDeviceIDs == original.hiddenPairedDeviceIDs)

        let old = try JSONDecoder().decode(SettingsManager.Settings.self, from: Data("{}".utf8))
        #expect(old.hiddenPairedDeviceIDs.isEmpty)
    }

    @Test("Reset clears hidden paired devices")
    func resetClears() {
        let m = makeManager()
        m.togglePairedDeviceHidden(id: "aa-bb-cc-dd-ee-ff")
        m.resetAllSettings()
        #expect(m.hiddenPairedDeviceIDs.isEmpty)
    }
}
