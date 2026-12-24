// FineTune/Audio/Engine/SilentOutputPulse.swift
import AudioToolbox
import CoreAudio
import os

/// Silence that makes macOS give a Bluetooth output back to this Mac. See `SilentOutputPulse`.
nonisolated protocol OutputSilencing: Sendable {
    @discardableResult func start(onOutputUID outputUID: String) -> Bool
    @discardableResult func start(onDevice deviceID: AudioDeviceID) -> Bool
    func stop()
}

/// Plays silence on one output device, through a private tap, until stopped.
///
/// Used to take back AirPods that another device (the phone) took over. Core Audio hides them
/// then, and making them the default output does nothing. What brings them back is the Mac
/// starting to play: audiomxd then asks Smart Routing for them. Plain output from FineTune
/// asks at media priority (201), which loses to the phone's media (301). IO that also records
/// makes audiomxd class the session as a call (501), and that wins, as picking the AirPods in
/// the Sound menu does. So the silence runs on a private aggregate of the output and a tap of
/// no process: the tap is the recording side and carries nothing. Nothing is heard.
nonisolated final class SilentOutputPulse: OutputSilencing, @unchecked Sendable {
    private let logger = Logger(subsystem: Bundle.main.bundleIdentifier ?? "FineTune", category: "SilentOutputPulse")
    private let lock = OSAllocatedUnfairLock()
    private var tapID: AudioObjectID = .unknown
    private var aggregateID: AudioDeviceID = .unknown
    private var procID: AudioDeviceIOProcID?
    /// The device the IO proc runs on: the aggregate, or an output of its own.
    private var ioDeviceID: AudioDeviceID = .unknown

    /// Starts playing silence on the output with this UID. Returns false if a step failed.
    @discardableResult
    func start(onOutputUID outputUID: String) -> Bool {
        lock.lock()
        defer { lock.unlock() }
        guard procID == nil, aggregateID == .unknown else { return false }

        let tapDescription = CATapDescription(stereoMixdownOfProcesses: [])
        tapDescription.uuid = UUID()
        tapDescription.isPrivate = true
        tapDescription.muteBehavior = .unmuted
        var newTapID = AudioObjectID.unknown
        let tapErr = AudioHardwareCreateProcessTap(tapDescription, &newTapID)
        guard tapErr == noErr, newTapID != .unknown else {
            logger.error("Could not create the empty tap: \(tapErr)")
            return false
        }
        tapID = newTapID

        let description: [String: Any] = [
            kAudioAggregateDeviceNameKey: "FineTune-Claim",
            kAudioAggregateDeviceUIDKey: UUID().uuidString,
            kAudioAggregateDeviceMainSubDeviceKey: outputUID,
            kAudioAggregateDeviceClockDeviceKey: outputUID,
            kAudioAggregateDeviceIsPrivateKey: true,
            kAudioAggregateDeviceIsStackedKey: false,
            // Off: auto-start waits until a tapped process plays, and this tap has none.
            kAudioAggregateDeviceTapAutoStartKey: false,
            kAudioAggregateDeviceSubDeviceListKey: [[kAudioSubDeviceUIDKey: outputUID]],
            kAudioAggregateDeviceTapListKey: [[
                kAudioSubTapDriftCompensationKey: false,
                kAudioSubTapUIDKey: tapDescription.uuid.uuidString
            ]]
        ]
        var newAggregateID = AudioDeviceID.unknown
        let aggErr = AudioHardwareCreateAggregateDevice(description as CFDictionary, &newAggregateID)
        guard aggErr == noErr, newAggregateID != .unknown else {
            logger.error("Could not create the claim aggregate: \(aggErr)")
            tearDown()
            return false
        }
        aggregateID = newAggregateID
        guard newAggregateID.waitUntilReady(timeout: 2.0) else {
            logger.error("The claim aggregate was not ready in time")
            tearDown()
            return false
        }

        return startIO(on: newAggregateID)
    }

    /// Plays plain silence on the output itself, without a tap. For headphones this Mac owns
    /// again but macOS still hides: only its routing service can show them, and it does so
    /// when something plays on them. Selecting them as the default is ignored until then.
    @discardableResult
    func start(onDevice deviceID: AudioDeviceID) -> Bool {
        lock.lock()
        defer { lock.unlock() }
        guard procID == nil, aggregateID == .unknown else { return false }
        return startIO(on: deviceID)
    }

    /// Caller holds the lock.
    private func startIO(on deviceID: AudioDeviceID) -> Bool {
        var newProcID: AudioDeviceIOProcID?
        let created = AudioDeviceCreateIOProcIDWithBlock(&newProcID, deviceID, nil) { _, _, _, outputData, _ in
            for buffer in UnsafeMutableAudioBufferListPointer(outputData) {
                if let data = buffer.mData { memset(data, 0, Int(buffer.mDataByteSize)) }
            }
        }
        guard created == noErr, let newProcID else {
            logger.error("Could not create the silent IO proc: \(created)")
            tearDown()
            return false
        }
        procID = newProcID
        ioDeviceID = deviceID
        let started = AudioDeviceStart(deviceID, newProcID)
        guard started == noErr else {
            logger.error("Could not start the silence: \(started)")
            tearDown()
            return false
        }
        return true
    }

    func stop() {
        lock.lock()
        defer { lock.unlock() }
        tearDown()
    }

    /// Caller holds the lock.
    private func tearDown() {
        if let procID {
            AudioDeviceStop(ioDeviceID, procID)
            AudioDeviceDestroyIOProcID(ioDeviceID, procID)
            self.procID = nil
            ioDeviceID = .unknown
        }
        if aggregateID != .unknown {
            AudioHardwareDestroyAggregateDevice(aggregateID)
            aggregateID = .unknown
        }
        if tapID != .unknown {
            AudioHardwareDestroyProcessTap(tapID)
            tapID = .unknown
        }
    }

    deinit {
        lock.lock()
        tearDown()
        lock.unlock()
    }
}
