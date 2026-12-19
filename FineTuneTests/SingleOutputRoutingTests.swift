// FineTuneTests/SingleOutputRoutingTests.swift
//
// Routing of an app in single mode when its output disconnects and when FineTune itself
// sets the default output.

import Testing
import Foundation
import AppKit
import AudioToolbox
@testable import FineTune

@Suite("Single-device output: routing")
@MainActor
struct SingleOutputRoutingTests {
    private let speakers = AudioDevice(id: AudioDeviceID(43), uid: "uid-speakers", name: "Speakers", icon: nil, supportsAutoEQ: false)
    private let tv = AudioDevice(id: AudioDeviceID(42), uid: "uid-tv", name: "LG TV", icon: nil, supportsAutoEQ: false)
    private let dock = AudioDevice(id: AudioDeviceID(44), uid: "uid-dock", name: "Dock", icon: nil, supportsAutoEQ: false)
    private let app = AudioApp(id: 4444, processObjectIDs: [911], name: "Player", icon: NSImage(), bundleID: "com.test.singleroute")

    private let deviceMonitor = MockAudioDeviceMonitor()
    private let deviceVolume: MockDeviceVolumeProviding
    private let processMonitor = StubProcessMonitor()
    private let taps = FakeTapFactory()
    private let engine: AudioEngine

    init() {
        let settings = SettingsManager(directory: FileManager.default.temporaryDirectory
            .appendingPathComponent("FineTuneTests-\(UUID().uuidString)"))
        // The speakers rank first, so they are the fallback when an output disconnects.
        settings.setDevicePriorityOrder([speakers.uid, tv.uid, dock.uid])
        for device in [speakers, tv, dock] { deviceMonitor.addOutputDevice(device) }

        deviceVolume = MockDeviceVolumeProviding(deviceMonitor: deviceMonitor)
        deviceVolume.volumes = [speakers.id: 0.6, tv.id: 0.6, dock.id: 0.6]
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
            processMonitor: processMonitor,
            deviceVolumeMonitor: deviceVolume,
            tapFactory: { app, uids, source in try taps.make(app: app, deviceUIDs: uids, source: source) },
            isAlive: { _ in true },
            isProcessRunning: { _ in true },
            startMonitorsAutomatically: false
        )
    }

    private func play() throws -> FakeTapController {
        processMonitor.activeApps = [app]
        processMonitor.onAppsChanged?([app])
        return try #require(taps.last)
    }

    @Test("Pinning the new default before the routing pass moves the tap")
    func pinPendingDefault() async throws {
        let tap = try play()
        #expect(engine.setDefaultOutputDevice(tv.id))
        engine.setDevice(for: app, deviceUID: tv.uid)
        await engine.waitForRoutingPasses()
        #expect(await waitUntil { tap.currentDeviceUIDs == [tv.uid] })
        #expect(!engine.isFollowingDefault(for: app))
    }

    @Test("Choosing the same output again retries a failed move")
    func retryFailedMove() async throws {
        let tap = try play()
        tap.switchError = FakeTapError()
        engine.setDevice(for: app, deviceUID: tv.uid)
        #expect(await waitUntil { tap.switchTargets.count == 1 })
        tap.switchError = nil
        engine.setDevice(for: app, deviceUID: tv.uid)
        #expect(await waitUntil { tap.currentDeviceUIDs == [tv.uid] })
    }

    private func makeDefault(_ device: AudioDevice) async {
        deviceVolume.defaultDeviceID = device.id
        let previousUID = deviceVolume.defaultDeviceUID
        deviceVolume.defaultDeviceUID = device.uid
        deviceVolume.onDefaultDeviceChanged?(previousUID, device.uid)
        await engine.waitForRoutingPasses()
        await settle()
    }

    @Test("An app whose pinned output disconnects plays on the default output")
    func pinnedOutputLostGoesToDefault() async throws {
        let tap = try play()
        await makeDefault(tv)
        engine.setDevice(for: app, deviceUID: dock.uid)
        #expect(await waitUntil { tap.currentDeviceUIDs == [dock.uid] })

        deviceMonitor.removeOutputDevice(uid: dock.uid)
        deviceMonitor.onDeviceDisconnected?(dock.uid, dock.name)
        await engine.waitForRoutingPasses()
        await settle()

        #expect(tap.currentDeviceUIDs == [tv.uid])
        #expect(engine.isFollowingDefault(for: app))
    }

    @Test("Choosing the output that already is the default does not hold back a later change")
    func choosingCurrentDefaultKeepsRouting() async throws {
        let tap = try play()
        #expect(engine.setDefaultOutputDevice(speakers.id))

        await makeDefault(tv)

        #expect(tap.currentDeviceUIDs == [tv.uid])
    }
}
