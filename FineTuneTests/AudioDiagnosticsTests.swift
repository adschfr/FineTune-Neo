import Foundation
import Testing
@testable import FineTune

struct AudioDiagnosticsTests {
    private let executable = "/Test/Neo.app/Contents/MacOS/FineTune"

    @Test func separatesOverlappingReports() throws {
        let log = """
        {"processImagePath":"\(executable)","eventMessage":"HALC::IOWorkLoop: skipping cycle due to overload"}
        {"processImagePath":"/Other/FineTune","eventMessage":"IOWorkLoop: skipping cycle due to overload"}
        {"processImagePath":"/usr/sbin/coreaudiod","eventMessage":"Audio IO Overload thread: 999"}
        {"count":3,"finished":true}
        """
        let counts = try #require(AudioDiagnostics.parse(Data(log.utf8), executable: executable))
        #expect(counts == .init(neo: 1, other: 1, system: 1))
    }

    @Test func distinguishesQuietFromUnavailable() {
        let quiet = Data(#"{"count":0,"finished":true}"#.utf8)
        #expect(AudioDiagnostics.parse(quiet, executable: executable) == .init())
        for invalid in ["", "invalid", "{}", #"{"count":5}"#] {
            #expect(AudioDiagnostics.parse(Data(invalid.utf8), executable: executable) == nil)
        }
    }

    @Test func copiedReportLeavesOutDeviceName() {
        let report = AudioDiagnostics(
            date: .now, deviceName: "Private Headphones", transport: .bluetooth,
            sampleRate: 48000, bufferFrames: 512, counts: nil
        ).report
        #expect(!report.contains("Private Headphones"))
        #expect(report.contains("Connection: Bluetooth"))
        #expect(!report.contains("Default output:"))
        #expect(report.contains("Sample rate: 48 kHz"))
        #expect(report.contains("512 frames"))
        #expect(report.contains("Audio logs unavailable"))
        #expect(!report.contains("Skipped cycles"))
    }

    @Test func reportKeepsUTCAndFractionalRates() {
        let result = AudioDiagnostics(
            date: Date(timeIntervalSince1970: 0), deviceName: nil, transport: .displayPort,
            sampleRate: 44100, bufferFrames: 256, counts: .init()
        )
        #expect(result.report.contains("1970-01-01T00:00:00Z"))
        #expect(result.report.contains("Connection: DisplayPort"))
        #expect(!result.report.contains("Default output:"))
        #expect(result.rateLabel() == "44.1 kHz")
        #expect(result.report.contains("Sample rate: 44.1 kHz"))
    }

    @Test func missingDeviceDoesNotHideLogs() {
        let report = AudioDiagnostics(
            date: .now, deviceName: nil, transport: .unknown,
            sampleRate: .nan, bufferFrames: 0, counts: .init(neo: 1)
        ).report
        #expect(report.contains("Sample rate: Unavailable"))
        #expect(report.contains("Buffer: Unavailable"))
        #expect(report.contains("Skipped cycles in Neo: 1"))
    }
}
