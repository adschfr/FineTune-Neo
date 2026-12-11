// FineTuneTests/DisconnectNotificationTests.swift
//
// The notification when the default output disconnects while the apps that follow it are
// silent, as on a TV that is switched off.

import Testing
import Foundation
import AppKit
import AudioToolbox
@testable import FineTune

@Suite("Notification when the default output disconnects")
@MainActor
struct DisconnectNotificationTests {
    private final class State {
        var running = true
        var posted: [(title: String, body: String)] = []
    }

    private let speakers = AudioDevice(id: AudioDeviceID(43), uid: "uid-speakers", name: "Speakers", icon: nil, supportsAutoEQ: false)
    private let tv = AudioDevice(id: AudioDeviceID(42), uid: "uid-tv", name: "LG TV", icon: nil, supportsAutoEQ: false)
    private let app = AudioApp(id: 4545, processObjectIDs: [912], name: "Player", icon: NSImage(), bundleID: "com.test.disconnectnote")

    private let state = State()
    private let deviceMonitor = MockAudioDeviceMonitor()
    private let deviceVolume: MockDeviceVolumeProviding
    private let processMonitor = StubProcessMonitor()
    private let taps = FakeTapFactory()
    private let engine: AudioEngine

    init() {
        let settings = SettingsManager(directory: FileManager.default.temporaryDirectory
            .appendingPathComponent("FineTuneTests-\(UUID().uuidString)"))
        settings.setDevicePriorityOrder([speakers.uid, tv.uid])
        for device in [speakers, tv] { deviceMonitor.addOutputDevice(device) }

        deviceVolume = MockDeviceVolumeProviding(deviceMonitor: deviceMonitor)
        deviceVolume.volumes = [speakers.id: 0.6, tv.id: 0.6]
        deviceVolume.defaultDeviceID = tv.id
        deviceVolume.defaultDeviceUID = tv.uid

        let permission = AudioRecordingPermission()
        permission.status = .authorized
        let taps = self.taps
        let state = self.state
        engine = AudioEngine(
            permission: permission,
            settingsManager: settings,
            autoEQProfileManager: AutoEQProfileManager.isolated(),
            deviceProvider: deviceMonitor,
            processMonitor: processMonitor,
            deviceVolumeMonitor: deviceVolume,
            tapFactory: { app, uids, source in try taps.make(app: app, deviceUIDs: uids, source: source) },
            isAlive: { _ in true },
            isProcessRunning: { _ in state.running },
            deviceNotifier: DeviceChangeNotifier { _, title, body in
                state.posted.append((title, body))
            },
            startMonitorsAutomatically: false
        )
    }

    @Test("The default output disconnects while the app is silent: one disconnect notification")
    func silentAppGetsDisconnectNotification() async throws {
        processMonitor.activeApps = [app]
        processMonitor.onAppsChanged?([app])
        let tap = try #require(taps.last)
        #expect(await waitUntil(timeout: .seconds(5)) { tap.currentDeviceUIDs == [tv.uid] })
        state.running = false

        // macOS reports the new default before the disconnect.
        deviceVolume.defaultDeviceID = speakers.id
        deviceVolume.defaultDeviceUID = speakers.uid
        deviceVolume.onDefaultDeviceChanged?(speakers.uid)
        await engine.waitForRoutingPasses()
        await settle()
        deviceMonitor.removeOutputDevice(uid: tv.uid)
        deviceMonitor.onDeviceDisconnected?(tv.uid, tv.name)
        await engine.waitForRoutingPasses()

        // Past the window of the default change, which would have been posted by then.
        try await Task.sleep(for: .milliseconds(1500))
        #expect(tap.currentDeviceUIDs == [speakers.uid])
        #expect(state.posted.map(\.title) == ["Audio Device Disconnected"])
        #expect(state.posted.first?.body == "\"LG TV\" disconnected. 1 app switched to Speakers")
    }
}
