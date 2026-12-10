// FineTuneTests/SupersededDeviceSwitchTests.swift
//
// Choosing a second output while the switch to the first is still running cancels the
// first switch. Its call returns although the tap never reached that output, and the
// gain of that output must not be applied to the tap.

import Testing
import Foundation
import AppKit
import AudioToolbox
@testable import FineTune

@Suite("A device switch replaced by a newer one")
@MainActor
struct SupersededDeviceSwitchTests {

    private func approx(_ a: Float, _ b: Float) -> Bool { abs(a - b) < 1e-5 }

    @Test("The gain of the discarded output is not applied")
    func discardedTargetGainIsNotApplied() async throws {
        let settings = SettingsManager(directory: FileManager.default.temporaryDirectory
            .appendingPathComponent("FineTuneTests-\(UUID().uuidString)"))
        let deviceMonitor = MockAudioDeviceMonitor()
        let tv = AudioDevice(id: AudioDeviceID(42), uid: "uid-tv", name: "LG TV", icon: nil, supportsAutoEQ: false)
        let speakers = AudioDevice(id: AudioDeviceID(43), uid: "uid-speakers", name: "Speakers", icon: nil, supportsAutoEQ: false)
        let monitor = AudioDevice(id: AudioDeviceID(44), uid: "uid-monitor", name: "Monitor", icon: nil, supportsAutoEQ: false)
        for device in [tv, speakers, monitor] { deviceMonitor.addOutputDevice(device) }

        let deviceVolume = MockDeviceVolumeProviding(deviceMonitor: deviceMonitor)
        deviceVolume.autoDetectedTiersByID = [tv.id: .software, speakers.id: .hardware, monitor.id: .software]
        deviceVolume.volumes = [tv.id: 0.25, speakers.id: 0.6, monitor.id: 0.5]
        deviceVolume.defaultDeviceID = tv.id
        deviceVolume.defaultDeviceUID = tv.uid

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
            tapFactory: { app, uids, _ in try taps.make(app: app, deviceUIDs: uids) },
            isAlive: { _ in true },
            startMonitorsAutomatically: false
        )

        let app = AudioApp(id: 4242, processObjectIDs: [], name: "Player", icon: NSImage(), bundleID: "com.test.superseded")
        engine.setVolume(for: app, to: 0.8)
        engine.setDevice(for: app, deviceUID: tv.uid)
        let tap = try #require(taps.last)
        #expect(approx(tap.volume, 0.2))

        // Speakers first, then the monitor while the first switch is still running.
        tap.holdsSwitch = true
        engine.setDevice(for: app, deviceUID: speakers.uid)
        #expect(await waitUntil { tap.switchTargets.count == 1 })
        engine.setDevice(for: app, deviceUID: monitor.uid)
        #expect(await waitUntil { tap.switchTargets.count == 2 })
        await settle()

        // Nothing has landed yet: the tap still plays on the TV with the TV's gain.
        #expect(tap.currentDeviceUIDs == [tv.uid])
        #expect(approx(tap.volume, 0.2), "gain \(tap.volume) while the switch to the monitor runs")

        tap.holdsSwitch = false
        #expect(await waitUntil { tap.currentDeviceUIDs == [monitor.uid] && approx(tap.volume, 0.4) })
    }
}
