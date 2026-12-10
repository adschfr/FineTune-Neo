// FineTuneTests/AutoEQCrossfadeProcessorTests.swift
//
// A crossfade builds a second AutoEQ processor for the target device and later makes it
// the tap's only one. It has to start in the preamp mode of the processor it replaces.

import Testing
import Foundation
@testable import FineTune

@Suite("AutoEQ processor of a crossfade's second tap")
@MainActor
struct AutoEQCrossfadeProcessorTests {

    /// One peaking filter, which passes DC unchanged, and a preamp of -6 dB.
    private let profile = AutoEQProfile(
        id: "test-profile", name: "Test", source: .imported, preampDB: -6,
        filters: [AutoEQFilter(type: .peaking, frequency: 1000, gainDB: 3, q: 1)]
    )

    /// Level of a constant 0.5 signal after the processor has settled.
    private func settledLevel(_ processor: AutoEQProcessor) -> Float {
        let frames = 4800
        let input = [Float](repeating: 0.5, count: frames * 2)
        var output = [Float](repeating: 0, count: frames * 2)
        processor.process(input: input, output: &output, frameCount: frames)
        return output[frames * 2 - 2]
    }

    @Test("A bypassed preamp stays bypassed")
    func keepsBypassedPreamp() {
        let primary = AutoEQProcessor(sampleRate: 48000)
        primary.setPreampEnabled(false)
        primary.updateProfile(profile)
        #expect(abs(settledLevel(primary) - 0.5) < 0.01)

        let second = AutoEQProcessor(sampleRate: 48000, continuing: primary, profile: nil)
        #expect(abs(settledLevel(second) - 0.5) < 0.01)

        let withOwnProfile = AutoEQProcessor(sampleRate: 48000, continuing: primary, profile: profile)
        #expect(abs(settledLevel(withOwnProfile) - 0.5) < 0.01)
    }

    @Test("An active preamp stays active")
    func keepsActivePreamp() {
        let primary = AutoEQProcessor(sampleRate: 48000)
        primary.updateProfile(profile)
        let second = AutoEQProcessor(sampleRate: 48000, continuing: primary, profile: nil)
        #expect(abs(settledLevel(second) - 0.25) < 0.01)
    }
}
