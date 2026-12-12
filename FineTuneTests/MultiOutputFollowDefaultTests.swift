// FineTuneTests/MultiOutputFollowDefaultTests.swift
//
// An app set to several outputs keeps the "follows the default" mark it had before. A
// change of the default output must not move its tap. With no output ticked it follows.
// MultiOutputHoldTests covers one ticked output, disconnects and reconnects.

import Testing
import Foundation
import AppKit
import AudioToolbox
@testable import FineTune

@Suite("Multi-device output while the default output changes")
@MainActor
struct MultiOutputFollowDefaultTests {
    private let speakers = AudioDevice(id: AudioDeviceID(43), uid: "uid-speakers", name: "Speakers", icon: nil, supportsAutoEQ: false)
    private let tv = AudioDevice(id: AudioDeviceID(42), uid: "uid-tv", name: "LG TV", icon: nil, supportsAutoEQ: false)
    private let headphones = AudioDevice(id: AudioDeviceID(44), uid: "uid-headphones", name: "Headphones", icon: nil, supportsAutoEQ: false)
    private let app = AudioApp(id: 4242, processObjectIDs: [], name: "Player", icon: NSImage(), bundleID: "com.test.multioutput")

    private let deviceMonitor = MockAudioDeviceMonitor()
    private let deviceVolume: MockDeviceVolumeProviding
    private let taps = FakeTapFactory()
    private let engine: AudioEngine

    init() {
        let settings = SettingsManager(directory: FileManager.default.temporaryDirectory
            .appendingPathComponent("FineTuneTests-\(UUID().uuidString)"))
        for device in [speakers, tv, headphones] { deviceMonitor.addOutputDevice(device) }

        deviceVolume = MockDeviceVolumeProviding(deviceMonitor: deviceMonitor)
        deviceVolume.volumes = [speakers.id: 0.6, tv.id: 0.6, headphones.id: 0.6]
        deviceVolume.defaultDeviceID = speakers.id
        deviceVolume.defaultDeviceUID = speakers.uid

        let permission = AudioRecordingPermission()
        permission.status = .authorized
        let taps = self.taps
        engine = AudioEngine(
            permission: permission,
            settingsManager: settings,
            autoEQProfileManager: AutoEQProfileManager.isolated(),
            deviceProvider: deviceMonitor,
            processMonitor: StubProcessMonitor(),
            deviceVolumeMonitor: deviceVolume,
            tapFactory: { app, uids, source in try taps.make(app: app, deviceUIDs: uids, source: source) },
            isAlive: { _ in true },
            // The app plays to the speakers, the default at the start.
            processOutputDeviceUIDs: { _ in ["uid-speakers"] },
            isBluetoothOutput: { _ in false },
            startMonitorsAutomatically: false
        )
    }

    /// The app's tap, following the default output, which is the speakers.
    private func tapOnSpeakers() throws -> FakeTapController {
        engine.setDevice(for: app, deviceUID: nil)
        let tap = try #require(taps.last)
        #expect(tap.currentDeviceUIDs == [speakers.uid])
        return tap
    }

    private func makeDefault(_ device: AudioDevice) async {
        deviceVolume.defaultDeviceID = device.id
        let previousUID = deviceVolume.defaultDeviceUID
        deviceVolume.defaultDeviceUID = device.uid
        deviceVolume.onDefaultDeviceChanged?(previousUID, device.uid)
        await engine.waitForRoutingPasses()
        await settle()
    }

    @Test("An app on two outputs stays on both when the default changes")
    func defaultChangeKeepsMultiOutput() async throws {
        let tap = try tapOnSpeakers()
        let both = [speakers.uid, tv.uid]
        engine.setSelectedDeviceUIDs(for: app, to: Set(both))
        engine.setDeviceSelectionMode(for: app, to: .multi)
        #expect(await waitUntil { tap.currentDeviceUIDs == both })

        await makeDefault(headphones)

        #expect(engine.getDeviceSelectionMode(for: app) == .multi)
        #expect(tap.currentDeviceUIDs == both)
    }

    @Test("A tap on two outputs captures the app on any device, not only on the default")
    func multiOutputTapUsesProcessWideTap() async throws {
        let tap = try tapOnSpeakers()
        #expect(tap.tapSourceDeviceUID == speakers.uid)

        let both = [speakers.uid, tv.uid]
        engine.setSelectedDeviceUIDs(for: app, to: Set(both))
        engine.setDeviceSelectionMode(for: app, to: .multi)
        #expect(await waitUntil { tap.currentDeviceUIDs == both })

        #expect(tap.tapSourceDeviceUID == nil)
    }

    @Test("An app in Multi with no ticked output follows the default")
    func defaultChangeMovesAppWithoutTickedOutput() async throws {
        let tap = try tapOnSpeakers()
        // No output is ticked, so the tap stays where it was.
        engine.setDeviceSelectionMode(for: app, to: .multi)
        #expect(tap.currentDeviceUIDs == [speakers.uid])

        await makeDefault(headphones)

        #expect(tap.currentDeviceUIDs == [headphones.uid])
    }
}
