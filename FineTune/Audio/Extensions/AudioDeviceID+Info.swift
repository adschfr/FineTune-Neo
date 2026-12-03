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

    /// Input devices the process currently does IO on.
    func readProcessInputDevices() -> [AudioDeviceID] {
        (try? readArray(kAudioProcessPropertyDevices, scope: .input, defaultValue: AudioDeviceID(0))) ?? []
    }

    /// True while the process runs output, i.e. may be playing. See `processPlaysOutput`.
    ///
    /// Reads the device list first: it is cheap (0.09 ms per process measured on macOS 27.2),
    /// while IsRunning, IsRunningInput and IsRunningOutput make coreaudiod walk every IO
    /// context in the system under its global lock (1.5–6 ms per process after a day of
    /// uptime). One pass of those over all ~57 audio processes held coreaudiod for 100–370 ms,
    /// and every other client waited, from FineTune's popup to the volume keys.
    func readProcessPlaysOutput() -> Bool {
        let outputDeviceCount = readProcessOutputDevices().count
        guard outputDeviceCount > 0 else { return false }
        return Self.processPlaysOutput(isRunning: readProcessIsRunning(), outputDeviceCount: outputDeviceCount)
    }

    /// Whether a process counts as playing: it runs IO and has an output device.
    ///
    /// IsRunning alone also covers processes that only record: Granola's dictation helper
    /// keeps the microphone open (IsRunning 1, one input device, no output), so its app
    /// counted as playing for as long as Granola ran. Its tap was never suspended, got no
    /// callbacks, and the health check rebuilt it every ~27 s, each time starting IO on the
    /// output (on AirPods a Smart Routing claim). The device list is also what changes first
    /// when output starts on macOS 27.2, which posts no IsRunningOutput change then.
    static func processPlaysOutput(isRunning: Bool, outputDeviceCount: Int) -> Bool {
        isRunning && outputDeviceCount > 0
    }

    /// True while the process records (call passthrough). Asks IsRunningInput only when the
    /// process has an input device, for the same cost reason as `readProcessPlaysOutput`.
    func readProcessCapturesInput() -> Bool {
        guard !readProcessInputDevices().isEmpty else { return false }
        return readProcessIsRunningInput()
    }
}
