// FineTuneTests/MultiOutputHoldTests.swift
//
// An app in Multi plays on its ticked outputs that are connected. A change of the default
// output does not move it. With none of them connected it follows the default, and it
// goes back when one returns.

import Testing
import Foundation
import AppKit
import AudioToolbox
@testable import FineTune

@Suite("Multi-device output: ticked outputs")
@MainActor
struct MultiOutputHoldTests {
    private let speakers = AudioDevice(id: AudioDeviceID(43), uid: "uid-speakers", name: "Speakers", icon: nil, supportsAutoEQ: false)
    private let tv = AudioDevice(id: AudioDeviceID(42), uid: "uid-tv", name: "LG TV", icon: nil, supportsAutoEQ: false)
    /// The one Bluetooth output.
    private let headphones = AudioDevice(id: AudioDeviceID(44), uid: "uid-headphones", name: "Headphones", icon: nil, supportsAutoEQ: false)
    private let app = AudioApp(id: 4343, processObjectIDs: [901], name: "Player", icon: NSImage(), bundleID: "com.test.multihold")

    private let settings: SettingsManager
    private let deviceMonitor = MockAudioDeviceMonitor()
    private let deviceVolume: MockDeviceVolumeProviding
    private let processMonitor = StubProcessMonitor()
    private let taps = FakeTapFactory()
    private let engine: AudioEngine

    init() {
        settings = SettingsManager(directory: FileManager.default.temporaryDirectory
            .appendingPathComponent("FineTuneTests-\(UUID().uuidString)"))
        // The speakers rank first, so a reconnecting output does not become the default.
        settings.setDevicePriorityOrder([speakers.uid, tv.uid, headphones.uid])
        for device in [speakers, tv, headphones] { deviceMonitor.addOutputDevice(device) }

        deviceVolume = MockDeviceVolumeProviding(deviceMonitor: deviceMonitor)
        deviceVolume.volumes = [speakers.id: 0.6, tv.id: 0.6, headphones.id: 0.6]
        deviceVolume.defaultDeviceID = speakers.id
        deviceVolume.defaultDeviceUID = speakers.uid

        let permission = AudioRecordingPermission()
        permission.status = .authorized
        let taps = self.taps
        let bluetoothID = headphones.id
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
            // The app plays to the speakers, the default at the start.
            processOutputDeviceUIDs: { _ in ["uid-speakers"] },
            isBluetoothOutput: { $0 == bluetoothID },
            startMonitorsAutomatically: false
        )
    }

    /// Starts playback. The app follows the default output, which is the speakers.
    private func play() throws -> FakeTapController {
        processMonitor.activeApps = [app]
        processMonitor.onAppsChanged?([app])
        let tap = try #require(taps.last)
        #expect(tap.currentDeviceUIDs == [speakers.uid])
        return tap
    }

    private func tick(_ devices: [AudioDevice]) async {
        engine.setSelectedDeviceUIDs(for: app, to: Set(devices.map(\.uid)))
        engine.setDeviceSelectionMode(for: app, to: .multi)
        await settle()
    }

    private func makeDefault(_ device: AudioDevice) async {
        deviceVolume.defaultDeviceID = device.id
        let previousUID = deviceVolume.defaultDeviceUID
        deviceVolume.defaultDeviceUID = device.uid
        deviceVolume.onDefaultDeviceChanged?(previousUID, device.uid)
        await engine.waitForRoutingPasses()
        await settle()
    }

    /// `newDefault` is the output macOS falls back to when the default itself disconnects.
    private func disconnect(_ device: AudioDevice, newDefault: AudioDevice? = nil) async {
        deviceMonitor.removeOutputDevice(uid: device.uid)
        if let newDefault {
            deviceVolume.defaultDeviceID = newDefault.id
            deviceVolume.defaultDeviceUID = newDefault.uid
        }
        deviceMonitor.onDeviceDisconnected?(device.uid, device.name)
        await engine.waitForRoutingPasses()
        await settle()
    }

    private func connect(_ device: AudioDevice) async {
        deviceMonitor.addOutputDevice(device)
        deviceMonitor.onDeviceConnected?(device.uid, device.name)
        await engine.waitForRoutingPasses()
        await settle()
    }

    @Test("An app with one ticked output stays on it when the default changes")
    func oneTickedOutputStays() async throws {
        let tap = try play()
        await tick([tv])
        #expect(tap.currentDeviceUIDs == [tv.uid])

        await makeDefault(headphones)

        #expect(tap.currentDeviceUIDs == [tv.uid])
    }

    @Test("A ticked Bluetooth output keeps playing when the default changes")
    func oneBluetoothOutputStays() async throws {
        let tap = try play()
        await tick([headphones])
        #expect(tap.currentDeviceUIDs == [headphones.uid])

        await makeDefault(tv)

        #expect(tap.currentDeviceUIDs == [headphones.uid])
        #expect(tap.suspendCount == 0)
    }

    @Test("A tap on one ticked output captures the app on any device, not only on the default")
    func oneTickedOutputUsesProcessWideTap() async throws {
        let tap = try play()
        #expect(tap.tapSourceDeviceUID == speakers.uid)

        await tick([speakers])

        #expect(tap.currentDeviceUIDs == [speakers.uid])
        #expect(tap.tapSourceDeviceUID == nil)
    }

    @Test("The remaining output keeps the app when the default output disconnects")
    func remainingOutputKeepsApp() async throws {
        let tap = try play()
        await tick([speakers, tv])
        await makeDefault(tv)
        #expect(tap.currentDeviceUIDs == [speakers.uid, tv.uid])

        // macOS falls back to the headphones.
        await disconnect(tv, newDefault: headphones)
        await makeDefault(headphones)

        #expect(tap.currentDeviceUIDs == [speakers.uid])
    }

    @Test("A disconnected output stays ticked")
    func disconnectKeepsSelection() async throws {
        _ = try play()
        await tick([speakers, tv])

        await disconnect(tv)

        let both: Set = [speakers.uid, tv.uid]
        #expect(engine.getSelectedDeviceUIDs(for: app) == both)
        #expect(settings.getSelectedDeviceUIDs(for: app.persistenceIdentifier) == both)
    }

    @Test("A ticked output joins again when it reconnects")
    func reconnectedOutputJoinsAgain() async throws {
        let tap = try play()
        await tick([speakers, tv])
        await disconnect(tv)
        #expect(tap.currentDeviceUIDs == [speakers.uid])

        await connect(tv)

        #expect(tap.currentDeviceUIDs == [speakers.uid, tv.uid])
    }

    @Test("With no ticked output connected the app follows the default and goes back later")
    func followsDefaultUntilOutputReturns() async throws {
        let tap = try play()
        await tick([tv])
        await disconnect(tv)
        #expect(tap.currentDeviceUIDs == [speakers.uid])

        await makeDefault(headphones)
        #expect(tap.currentDeviceUIDs == [headphones.uid])

        await connect(tv)
        #expect(tap.currentDeviceUIDs == [tv.uid])
    }

    @Test("A ticked output that was missing at launch joins when it connects")
    func outputMissingAtLaunchJoins() async throws {
        settings.setDeviceSelectionMode(for: app.persistenceIdentifier, to: .multi)
        settings.setSelectedDeviceUIDs(for: app.persistenceIdentifier, to: [speakers.uid, tv.uid])
        deviceMonitor.removeOutputDevice(uid: tv.uid)
        let tap = try play()

        await connect(tv)

        #expect(tap.currentDeviceUIDs == [speakers.uid, tv.uid])
    }

    @Test("An output the app was pinned to earlier does not take it out of Multi")
    func earlierPinDoesNotMoveApp() async throws {
        let tap = try play()
        engine.setDevice(for: app, deviceUID: tv.uid)
        #expect(await waitUntil { tap.currentDeviceUIDs == [tv.uid] })
        await disconnect(tv)
        await tick([speakers, headphones])
        let ticked = [headphones.uid, speakers.uid]
        #expect(tap.currentDeviceUIDs == ticked)

        await connect(tv)

        #expect(tap.currentDeviceUIDs == ticked)
        #expect(engine.getDeviceSelectionMode(for: app) == .multi)
    }

    @Test("A rebuilt tap is on the ticked output, not on the default")
    func rebuiltTapKeepsTickedOutput() async throws {
        let oldTap = try play()
        await tick([tv])
        #expect(oldTap.currentDeviceUIDs == [tv.uid])

        // A process set the tap rejects makes the engine build a new one.
        oldTap.updateProcessesResult = false
        let withHelper = AudioApp(id: app.id, processObjectIDs: [901, 902], name: app.name, icon: NSImage(), bundleID: app.bundleID)
        processMonitor.activeApps = [withHelper]
        processMonitor.onAppsChanged?([withHelper])

        #expect(await waitUntil { taps.created.count == 2 })
        #expect(taps.last?.currentDeviceUIDs == [tv.uid])
    }

    @Test("The tap on the remaining output captures the app on any device")
    func remainingOutputUsesProcessWideTap() async throws {
        let tap = try play()
        await tick([speakers, tv])

        await disconnect(tv)

        #expect(tap.currentDeviceUIDs == [speakers.uid])
        #expect(tap.tapSourceDeviceUID == nil)
    }

    @Test("An output that disconnects and reconnects at once is used again")
    func quickReconnectKeepsBothOutputs() async throws {
        let tap = try play()
        await tick([speakers, tv])

        deviceMonitor.removeOutputDevice(uid: tv.uid)
        deviceMonitor.onDeviceDisconnected?(tv.uid, tv.name)
        await connect(tv)

        #expect(tap.currentDeviceUIDs == [speakers.uid, tv.uid])
    }

    @Test("An app stays on its only ticked output when it disconnects and reconnects at once")
    func quickReconnectOfOnlyOutput() async throws {
        let tap = try play()
        await tick([tv])

        deviceMonitor.removeOutputDevice(uid: tv.uid)
        deviceMonitor.onDeviceDisconnected?(tv.uid, tv.name)
        await connect(tv)

        #expect(tap.currentDeviceUIDs == [tv.uid])
    }

    @Test("Two ticked outputs that disconnect together leave the app on the default")
    func bothOutputsVanishTogether() async throws {
        let dock = AudioDevice(id: AudioDeviceID(45), uid: "uid-dock", name: "Dock", icon: nil, supportsAutoEQ: false)
        deviceMonitor.addOutputDevice(dock)
        let tap = try play()
        await tick([tv, dock])
        #expect(tap.currentDeviceUIDs == [dock.uid, tv.uid])

        // The device list changes once, then each output is reported.
        deviceMonitor.removeOutputDevice(uid: tv.uid)
        deviceMonitor.removeOutputDevice(uid: dock.uid)
        deviceMonitor.onDeviceDisconnected?(tv.uid, tv.name)
        deviceMonitor.onDeviceDisconnected?(dock.uid, dock.name)
        await engine.waitForRoutingPasses()
        await settle()

        #expect(tap.currentDeviceUIDs == [speakers.uid])
    }

    @Test("When the last ticked output disconnects the app goes to the default output")
    func lastOutputGoneFollowsCurrentDefault() async throws {
        let tap = try play()
        await tick([tv])
        await makeDefault(headphones)
        #expect(tap.currentDeviceUIDs == [tv.uid])

        await disconnect(tv)

        #expect(tap.currentDeviceUIDs == [headphones.uid])
    }

    @Test("With the last output unticked the app follows the default")
    func untickingLastOutputFollowsDefault() async throws {
        let tap = try play()
        await tick([tv])

        engine.setSelectedDeviceUIDs(for: app, to: [])
        await settle()
        #expect(tap.currentDeviceUIDs == [speakers.uid])

        await makeDefault(headphones)
        #expect(tap.currentDeviceUIDs == [headphones.uid])
    }

    @Test("Unticking every output of a rebuilt tap leaves the app on the default")
    func untickAfterRebuildFollowsDefault() async throws {
        let oldTap = try play()
        await tick([tv, headphones])
        oldTap.updateProcessesResult = false
        let withHelper = AudioApp(id: app.id, processObjectIDs: [901, 902], name: app.name, icon: NSImage(), bundleID: app.bundleID)
        processMonitor.activeApps = [withHelper]
        processMonitor.onAppsChanged?([withHelper])
        #expect(await waitUntil { taps.created.count == 2 })
        let tap = try #require(taps.last)

        engine.setSelectedDeviceUIDs(for: app, to: [])
        await settle()

        #expect(tap.currentDeviceUIDs == [speakers.uid])
    }

    @Test("An output ticked while a default change moves the app is used")
    func tickDuringDefaultChange() async throws {
        let tap = try play()
        tap.holdsSwitch = true
        deviceVolume.defaultDeviceID = headphones.id
        let previousUID = deviceVolume.defaultDeviceUID
        deviceVolume.defaultDeviceUID = headphones.uid
        deviceVolume.onDefaultDeviceChanged?(previousUID, headphones.uid)
        #expect(await waitUntil { tap.switchTargets == [[headphones.uid]] })

        engine.setSelectedDeviceUIDs(for: app, to: [speakers.uid])
        engine.setDeviceSelectionMode(for: app, to: .multi)
        await settle()
        tap.holdsSwitch = false
        await engine.waitForRoutingPasses()
        await settle()

        #expect(tap.currentDeviceUIDs == [speakers.uid])
    }

    @Test("A tap whose last output disconnects with no other output left is not rebuilt on it")
    func noRebuildOnVanishedOnlyOutput() async throws {
        for device in [tv, headphones] { deviceMonitor.removeOutputDevice(uid: device.uid) }
        let tap = try play()
        await tick([speakers])

        deviceMonitor.removeOutputDevice(uid: speakers.uid)
        deviceVolume.defaultDeviceID = .unknown
        deviceVolume.defaultDeviceUID = nil
        deviceMonitor.onDeviceDisconnected?(speakers.uid, speakers.name)
        await engine.waitForRoutingPasses()
        await settle()

        #expect(tap.rebuildCount == 0)
    }

    @Test("At launch with no ticked output connected the app follows the default")
    func launchWithoutTickedOutputFollowsDefault() async throws {
        // An earlier pin to another output.
        settings.setDeviceRouting(for: app.persistenceIdentifier, deviceUID: headphones.uid)
        settings.setDeviceSelectionMode(for: app.persistenceIdentifier, to: .multi)
        settings.setSelectedDeviceUIDs(for: app.persistenceIdentifier, to: [tv.uid])
        deviceMonitor.removeOutputDevice(uid: tv.uid)

        let tap = try play()

        await connect(tv)
        #expect(tap.currentDeviceUIDs == [tv.uid])
    }

    @Test("A tap on a Bluetooth fallback is stopped before it moves to its ticked output")
    func bluetoothFallbackIsReleased() async throws {
        // The TV ranks first, so it becomes the default when it connects.
        settings.setDevicePriorityOrder([tv.uid, speakers.uid, headphones.uid])
        let tap = try play()
        await tick([tv])
        await disconnect(tv)
        await makeDefault(headphones)
        #expect(tap.currentDeviceUIDs == [headphones.uid])

        await connect(tv)

        #expect(tap.currentDeviceUIDs == [tv.uid])
        #expect(tap.suspendedAtSwitch.last == true)
        #expect(!tap.isSuspended)
    }

    @Test("An app switched to Multi stays where it is until an output is ticked")
    func switchToMultiWithoutTicksStays() async throws {
        let tap = try play()
        engine.setDevice(for: app, deviceUID: tv.uid)
        #expect(await waitUntil { tap.currentDeviceUIDs == [tv.uid] })

        engine.setDeviceSelectionMode(for: app, to: .multi)
        await settle()

        #expect(tap.currentDeviceUIDs == [tv.uid])
        #expect(!engine.isFollowingDefault(for: app))
    }

    @Test("Back in single mode the app plays on the output it is pinned to")
    func backToSingleUsesSavedPin() async throws {
        let tap = try play()
        engine.setDevice(for: app, deviceUID: tv.uid)
        #expect(await waitUntil { tap.currentDeviceUIDs == [tv.uid] })
        await tick([tv])
        await disconnect(tv)
        #expect(tap.currentDeviceUIDs == [speakers.uid])
        await connect(tv)
        #expect(tap.currentDeviceUIDs == [tv.uid])

        engine.setDeviceSelectionMode(for: app, to: .single)
        await settle()

        #expect(tap.currentDeviceUIDs == [tv.uid])
        #expect(!engine.isFollowingDefault(for: app))
    }

    @Test("Back in single mode an app without a pin follows the default")
    func backToSingleFollowsDefault() async throws {
        settings.setDeviceSelectionMode(for: app.persistenceIdentifier, to: .multi)
        settings.setSelectedDeviceUIDs(for: app.persistenceIdentifier, to: [tv.uid])
        processMonitor.activeApps = [app]
        processMonitor.onAppsChanged?([app])
        let tap = try #require(taps.last)
        #expect(tap.currentDeviceUIDs == [tv.uid])

        engine.setDeviceSelectionMode(for: app, to: .single)
        await settle()

        #expect(tap.currentDeviceUIDs == [speakers.uid])
        #expect(engine.isFollowingDefault(for: app))
    }

    @Test("Ignoring an app cancels the effect of a queued output selection")
    func ignoredAppStaysUntapped() async throws {
        let tap = try play()
        let createdBefore = taps.created.count
        engine.setDeviceSelectionMode(for: app, to: .multi)
        engine.setSelectedDeviceUIDs(for: app, to: [tv.uid])
        // Stay on the main actor until ignoreApp has removed the tap.
        engine.ignoreApp(app)
        await engine.waitForRoutingPasses()

        #expect(tap.isInvalidated)
        #expect(taps.created.count == createdBefore)
        #expect(engine.getDeviceUID(for: app) == nil)
    }
}
