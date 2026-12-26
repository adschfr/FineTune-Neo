// FineTuneTests/OutputTakeBackTests.swift
//
// A click on headphones another device uses claims them for this Mac and selects them.

import Testing
import Foundation
import AudioToolbox
@testable import FineTune

private nonisolated final class FakeSilence: OutputSilencing, @unchecked Sendable {
    private let lock = NSLock()
    private var recorded: [String] = []
    var calls: [String] { lock.withLock { recorded } }
    func start(onOutputUID outputUID: String) -> Bool { lock.withLock { recorded.append("uid \(outputUID)") }; return true }
    func start(onDevice deviceID: AudioDeviceID) -> Bool { lock.withLock { recorded.append("device \(deviceID)") }; return true }
    func stop() {}
}

@MainActor
private final class ReconnectLog {
    var addresses: [String] = []
    var onReconnect: (() -> Void)?
}

@Suite("Taking back an output in use elsewhere")
@MainActor
struct OutputTakeBackTests {
    private let speakers = AudioDevice(id: AudioDeviceID(43), uid: "uid-speakers", name: "Speakers", icon: nil, supportsAutoEQ: false)
    private let airPods = AudioDevice(id: AudioDeviceID(42), uid: "uid-airpods", name: "AirPods", icon: nil, supportsAutoEQ: false)
    private let deviceMonitor = MockAudioDeviceMonitor()
    private let deviceVolume: MockDeviceVolumeProviding
    private let silence = FakeSilence()
    private let reconnects = ReconnectLog()
    private let engine: AudioEngine

    init() {
        let settings = SettingsManager(directory: FileManager.default.temporaryDirectory
            .appendingPathComponent("FineTuneTests-\(UUID().uuidString)"))
        deviceMonitor.addOutputDevice(speakers)
        deviceVolume = MockDeviceVolumeProviding(deviceMonitor: deviceMonitor)
        deviceVolume.defaultDeviceID = speakers.id
        deviceVolume.defaultDeviceUID = speakers.uid
        let silence = self.silence
        let reconnects = self.reconnects
        engine = AudioEngine(
            permission: AudioRecordingPermission(),
            settingsManager: settings,
            autoEQProfileManager: AutoEQProfileManager.isolated(),
            deviceProvider: deviceMonitor,
            processMonitor: StubProcessMonitor(),
            deviceVolumeMonitor: deviceVolume,
            // Parallel suites block the main actor for seconds; the claim must not run out meanwhile.
            outputClaimTimeout: .seconds(120),
            outputReconnectTimeout: .seconds(120),
            makeOutputSilence: { silence },
            reconnectBluetooth: { reconnects.addresses.append($0); reconnects.onReconnect?(); return true },
            startMonitorsAutomatically: false
        )
    }

    @Test("A listed output is claimed and becomes the default")
    func listedOutput() async {
        let monitor = deviceMonitor
        monitor.addOutputDevice(airPods)
        monitor.ownership[airPods.id] = false
        monitor.onClaim = { monitor.ownership[$0.id] = true; return true }

        engine.useOutputInUseElsewhere(airPods)

        #expect(await waitUntil { engine.claimingOutputUID == nil })
        #expect(monitor.claimedUIDs == [airPods.uid])
        #expect(deviceVolume.setDefaultDeviceCalls == [airPods.id])
        #expect(silence.calls.isEmpty)
    }

    @Test("A hidden output that is ours gets silence played on it until macOS lists it")
    func hiddenOutput() async {
        let monitor = deviceMonitor
        let airPods = self.airPods
        monitor.outputsInUseElsewhere = [airPods]
        monitor.onClaim = { monitor.ownership[$0.id] = true; return true }

        engine.useOutputInUseElsewhere(airPods)
        #expect(await waitUntil { silence.calls.first == "device 42" })
        #expect(deviceVolume.setDefaultDeviceCalls.isEmpty)

        monitor.outputsInUseElsewhere = []
        monitor.addOutputDevice(airPods)
        #expect(await waitUntil { engine.claimingOutputUID == nil })
        #expect(deviceVolume.setDefaultDeviceCalls == [airPods.id])
    }

    @Test("An output that stays hidden is reconnected once and then selected")
    func hiddenOutputStaysHidden() async {
        let monitor = deviceMonitor
        let hidden = AudioDevice(id: AudioDeviceID(42), uid: "A1-B2-C3-D4-E5-F6:output", name: "AirPods", icon: nil, supportsAutoEQ: false)
        let back = AudioDevice(id: AudioDeviceID(52), uid: hidden.uid, name: "AirPods", icon: nil, supportsAutoEQ: false)
        monitor.outputsInUseElsewhere = [hidden]
        monitor.onClaim = { monitor.ownership[$0.id] = true; return true }
        reconnects.onReconnect = { monitor.outputsInUseElsewhere = []; monitor.addOutputDevice(back) }

        engine.useOutputInUseElsewhere(hidden)

        #expect(await waitUntil { engine.claimingOutputUID == nil })
        #expect(silence.calls == ["device 42", "device 42"])
        #expect(reconnects.addresses == ["A1-B2-C3-D4-E5-F6"])
        #expect(deviceVolume.setDefaultDeviceCalls == [back.id])
    }

    @Test("An output the other device claims again after the reconnect is claimed once more")
    func reconnectedOutputIsClaimedAgain() async {
        let monitor = deviceMonitor
        let hidden = AudioDevice(id: AudioDeviceID(42), uid: "A1-B2-C3-D4-E5-F6:output", name: "AirPods", icon: nil, supportsAutoEQ: false)
        let back = AudioDevice(id: AudioDeviceID(52), uid: hidden.uid, name: "AirPods", icon: nil, supportsAutoEQ: false)
        monitor.outputsInUseElsewhere = [hidden]
        monitor.onClaim = { monitor.ownership[$0.id] = true; return true }
        reconnects.onReconnect = {
            monitor.outputsInUseElsewhere = []
            monitor.ownership[back.id] = false
            monitor.addOutputDevice(back)
        }

        engine.useOutputInUseElsewhere(hidden)

        #expect(await waitUntil { engine.claimingOutputUID == nil })
        #expect(monitor.claimedUIDs.count == 2)
        #expect(reconnects.addresses.count == 1)
        #expect(deviceVolume.setDefaultDeviceCalls == [back.id])
    }

    @Test("The output stays in the list while it reconnects, and only once")
    func outputStaysListedWhileReconnecting() async {
        let monitor = deviceMonitor
        let hidden = AudioDevice(id: AudioDeviceID(42), uid: "A1-B2-C3-D4-E5-F6:output", name: "AirPods", icon: nil, supportsAutoEQ: false)
        monitor.outputsInUseElsewhere = [hidden]
        monitor.onClaim = { monitor.ownership[$0.id] = true; return true }
        // Disconnected: Core Audio has no trace of it.
        reconnects.onReconnect = { monitor.outputsInUseElsewhere = [] }

        engine.useOutputInUseElsewhere(hidden)
        #expect(engine.outputsInUseElsewhere.map(\.uid) == [hidden.uid])

        #expect(await waitUntil { !reconnects.addresses.isEmpty })
        #expect(engine.outputsInUseElsewhere.map(\.uid) == [hidden.uid])

        monitor.addOutputDevice(hidden)
        #expect(engine.outputsInUseElsewhere.isEmpty)
        #expect(await waitUntil { engine.claimingOutputUID == nil })
    }

    @Test("Only a Bluetooth output UID has an address")
    func addressFromUID() {
        #expect(AudioDeviceMonitor.bluetoothAddress(fromOutputUID: "A1-B2-C3-D4-E5-F6:output") == "A1-B2-C3-D4-E5-F6")
        #expect(AudioDeviceMonitor.bluetoothAddress(fromOutputUID: "BuiltInSpeakerDevice") == nil)
    }

    @Test("Where a claim is not possible, silence on the current output asks for it")
    func claimNotPossible() async {
        let monitor = deviceMonitor
        monitor.outputsInUseElsewhere = [airPods]

        engine.useOutputInUseElsewhere(airPods)
        #expect(await waitUntil { silence.calls == ["uid uid-speakers"] })

        monitor.addOutputDevice(airPods)
        #expect(await waitUntil { engine.claimingOutputUID == nil })
        #expect(deviceVolume.setDefaultDeviceCalls == [airPods.id])
    }
}
