// FineTune/Audio/Extensions/AudioDeviceID+Info.swift
import AudioToolbox
import Foundation

// MARK: - Device Information

nonisolated extension AudioDeviceID {
    func readDeviceName() throws -> String {
        try readString(kAudioObjectPropertyName)
    }

    func readDeviceUID() throws -> String {
        try readString(kAudioDevicePropertyDeviceUID)
    }

    func readNominalSampleRate() throws -> Float64 {
        try read(kAudioDevicePropertyNominalSampleRate, defaultValue: Float64(48000))
    }

    func readTransportType() -> TransportType {
        let raw = (try? read(kAudioDevicePropertyTransportType, defaultValue: UInt32(0))) ?? 0
        return TransportType(rawValue: raw)
    }
}

// MARK: - Tap Properties

nonisolated extension AudioObjectID {
    func readAudioTapStreamBasicDescription() throws -> AudioStreamBasicDescription {
        try read(kAudioTapPropertyFormat, defaultValue: AudioStreamBasicDescription())
    }
}

// MARK: - Process Properties

nonisolated extension AudioObjectID {
    func readProcessPID() throws -> pid_t {
        try read(kAudioProcessPropertyPID, defaultValue: pid_t(0))
    }

    func readProcessIsRunning() -> Bool {
        (try? readBool(kAudioProcessPropertyIsRunning)) ?? false
    }

    /// True while the process has an active input (microphone) IOProc.
    /// Used to detect call apps: a process playing audio while capturing
    /// input is almost certainly running voice-processing I/O.
    func readProcessIsRunningInput() -> Bool {
        (try? readBool(kAudioProcessPropertyIsRunningInput)) ?? false
    }

    func readProcessBundleID() -> String? {
        try? readString(kAudioProcessPropertyBundleID)
    }

    /// Output devices the process currently does IO on.
    func readProcessOutputDevices() -> [AudioDeviceID] {
        (try? readArray(kAudioProcessPropertyDevices, scope: .output, defaultValue: AudioDeviceID(0))) ?? []
    }

    /// True while the process runs output, i.e. may be playing. See `processPlaysOutput`.
    func readProcessPlaysOutput() -> Bool {
        let isRunning = readProcessIsRunning()
        guard isRunning else { return false }
        let isRunningOutput = (try? readBool(kAudioProcessPropertyIsRunningOutput)) ?? false
        return Self.processPlaysOutput(
            isRunning: isRunning,
            isRunningOutput: isRunningOutput,
            outputDeviceCount: isRunningOutput ? 0 : readProcessOutputDevices().count
        )
    }

    /// Whether a process counts as playing. IsRunning alone also covers processes that only
    /// record: Granola's dictation helper keeps the microphone open (IsRunning 1, one input
    /// device, no output), so its app counted as playing for as long as Granola ran. Its tap
    /// was never suspended, delivered no callbacks, and the health check rebuilt it every
    /// ~27 s, each time starting IO on the output (on AirPods a Smart Routing claim) and
    /// slowing coreaudiod down for every client. The output device list is checked too
    /// because on macOS 27.2 IsRunningOutput is not posted when output starts, while the
    /// list changes within milliseconds.
    static func processPlaysOutput(isRunning: Bool, isRunningOutput: Bool, outputDeviceCount: Int) -> Bool {
        isRunning && (isRunningOutput || outputDeviceCount > 0)
    }
}
