// FineTuneTests/MultiOutputFollowDefaultTests.swift
//
// An app set to several outputs keeps the "follows the default" mark it had before. A
// change of the default output must not move its tap to that one device.

import Testing
import Foundation
import AppKit
import AudioToolbox
@testable import FineTune

@Suite("Multi-device output while the default output changes")
@MainActor
struct MultiOutputFollowDefaultTests {

    @Test("An app on two outputs stays on both when the default changes")
    func defaultChangeKeepsMultiOutput() async throws {
        let settings = SettingsManager(directory: FileManager.default.temporaryDirectory
            .appendingPathComponent("FineTuneTests-\(UUID().uuidString)"))
        let deviceMonitor = MockAudioDeviceMonitor()
        let speakers = AudioDevice(id: AudioDeviceID(43), uid: "uid-speakers", name: "Speakers", icon: nil, supportsAutoEQ: false)
        let tv = AudioDevice(id: AudioDeviceID(42), uid: "uid-tv", name: "LG TV", icon: nil, supportsAutoEQ: false)
        let headphones = AudioDevice(id: AudioDeviceID(44), uid: "uid-headphones", name: "Headphones", icon: nil, supportsAutoEQ: false)
        for device in [speakers, tv, headphones] { deviceMonitor.addOutputDevice(device) }

        let deviceVolume = MockDeviceVolumeProviding(deviceMonitor: deviceMonitor)
        deviceVolume.volumes = [speakers.id: 0.6, tv.id: 0.6, headphones.id: 0.6]
        deviceVolume.defaultDeviceID = speakers.id
        deviceVolume.defaultDeviceUID = speakers.uid

        let permission = AudioRecordingPermission()
        permission.status = .authorized
        let taps = FakeTapFactory()
        let engine = AudioEngine(
            permission: permission,
            settingsManager: settings,
            autoEQProfileManager: AutoEQProfileManager.isolated(),
            deviceProvider: deviceMonitor,
            processMonitor: StubProcessMonitor(),
            deviceVolumeMonitor: deviceVolume,
            tapFactory: { app, uids, source in try taps.make(app: app, deviceUIDs: uids, source: source) },
            isAlive: { _ in true },
            startMonitorsAutomatically: false
        )

        let app = AudioApp(id: 4242, processObjectIDs: [], name: "Player", icon: NSImage(), bundleID: "com.test.multioutput")
        engine.setDevice(for: app, deviceUID: nil)
        let tap = try #require(taps.last)
        #expect(tap.currentDeviceUIDs == [speakers.uid])

        let both = [speakers.uid, tv.uid]
        engine.setSelectedDeviceUIDs(for: app, to: Set(both))
        engine.setDeviceSelectionMode(for: app, to: .multi)
        #expect(await waitUntil { tap.currentDeviceUIDs == both })

        deviceVolume.defaultDeviceID = headphones.id
        deviceVolume.defaultDeviceUID = headphones.uid
        deviceVolume.onDefaultDeviceChanged?(headphones.uid)
        await engine.waitForRoutingPasses()
        await settle()

        #expect(engine.getDeviceSelectionMode(for: app) == .multi)
        #expect(tap.currentDeviceUIDs == both)
    }
}
