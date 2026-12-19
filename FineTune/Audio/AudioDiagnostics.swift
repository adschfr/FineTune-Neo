import CoreAudio
import Foundation

nonisolated struct AudioDiagnostics: Sendable {
    let date: Date
    let deviceName: String?
    let transport: TransportType
    let sampleRate: Double?
    let bufferFrames: UInt32?
    let counts: Counts?

    struct Counts: Equatable, Sendable {
        var neo = 0
        var other = 0
        var system = 0
    }

    static func collect() -> Self {
        let date = Date()
        let device = try? AudioDeviceID.readDefaultOutputDevice()
        let name = try? device?.readDeviceName()
        let transport = device?.readTransportType() ?? .unknown
        let rate = try? device?.readNominalSampleRate()
        let frames = try? device?.read(kAudioDevicePropertyBufferFrameSize, defaultValue: UInt32(0))
        return Self(
            date: date, deviceName: name, transport: transport,
            sampleRate: rate, bufferFrames: frames, counts: recentCounts()
        )
    }

    var versionLine: String {
        let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "?"
        return "FineTune Neo \(version) · macOS \(ProcessInfo.processInfo.operatingSystemVersionString)"
    }

    var rateLabel: String {
        guard let sampleRate, sampleRate.isFinite, sampleRate > 0 else { return "Unavailable" }
        return DeviceInspectorInfo.formatSampleRate(sampleRate)
    }

    var bufferLabel: String {
        guard let bufferFrames, bufferFrames > 0 else { return "Unavailable" }
        return "\(bufferFrames) frames"
    }

    static let logPeriod = "Last 5 minutes across all outputs"
    static let logNote = "Log entries can overlap or be missing."

    var report: String {
        var lines = [
            versionLine,
            date.ISO8601Format(),
            "Connection: \(transport.displayLabel)",
            "Sample rate: \(rateLabel)",
            "Buffer: \(bufferLabel)",
            "",
            Self.logPeriod
        ]
        if let counts {
            lines += [
                "Skipped cycles in Neo: \(counts.neo)",
                "Skipped cycles in other processes: \(counts.other)",
                "Core Audio overload messages: \(counts.system)",
                Self.logNote
            ]
        } else {
            lines.append("Audio logs unavailable.")
        }
        return lines.joined(separator: "\n")
    }

    private static let skipped = "IOWorkLoop: skipping cycle due to overload"
    private static let overload = "Audio IO Overload thread:"

    private static func recentCounts() -> Counts? {
        let process = Process()
        let pipe = Pipe()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/log")
        process.arguments = [
            "show", "--style", "ndjson", "--last", "5m", "--predicate",
            "(subsystem == \"com.apple.coreaudio\" AND eventMessage CONTAINS \"\(skipped)\") OR " +
            "(process == \"coreaudiod\" AND eventMessage CONTAINS \"\(overload)\")"
        ]
        process.standardOutput = pipe
        process.standardError = FileHandle.nullDevice
        do {
            try process.run()
            let timeout = DispatchWorkItem { if process.isRunning { process.terminate() } }
            DispatchQueue.global(qos: .utility).asyncAfter(deadline: .now() + 15, execute: timeout)
            defer {
                timeout.cancel()
                if process.isRunning {
                    process.terminate()
                    process.waitUntilExit()
                }
            }
            var data = Data()
            while let chunk = try pipe.fileHandleForReading.read(upToCount: 65536), !chunk.isEmpty {
                // A sustained overload can produce thousands of messages.
                guard data.count + chunk.count <= 16 * 1024 * 1024 else { return nil }
                data.append(chunk)
            }
            process.waitUntilExit()
            guard process.terminationStatus == 0, let path = Bundle.main.executablePath else { return nil }
            return parse(data, executable: path)
        } catch {
            return nil
        }
    }

    private struct Entry: Decodable {
        let eventMessage: String?
        let processImagePath: String?
        let count: Int?
    }

    static func parse(_ data: Data, executable: String) -> Counts? {
        let decoder = JSONDecoder()
        var counts = Counts()
        var total: Int?
        for line in data.split(separator: 10) {
            guard let entry = try? decoder.decode(Entry.self, from: line) else { return nil }
            if let count = entry.count {
                total = count
            } else if let message = entry.eventMessage, let path = entry.processImagePath {
                if message.contains(skipped) {
                    if path == executable { counts.neo += 1 } else { counts.other += 1 }
                } else if message.contains(overload), path.hasSuffix("/coreaudiod") {
                    counts.system += 1
                } else {
                    return nil
                }
            } else {
                return nil
            }
        }
        // An empty or truncated stream is not evidence that the log was quiet.
        guard total == counts.neo + counts.other + counts.system else { return nil }
        return counts
    }
}
