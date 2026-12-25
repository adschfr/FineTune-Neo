// FineTuneTests/VUMeterTests.swift
import Foundation
import Testing
@testable import FineTune

@Suite("VU meter peak marker")
@MainActor
struct VUMeterTests {
    @Test("A peak below the lowest threshold lights no bar", arguments: [-200, -60, -40.1] as [Float])
    func belowRange(db: Float) {
        #expect(VUMeterBar.peakBarIndex(for: powf(10, db / 20)) == nil)
    }

    @Test("Silence and invalid peaks light no bar", arguments: [0, .nan] as [Float])
    func silence(peak: Float) {
        #expect(VUMeterBar.peakBarIndex(for: peak) == nil)
    }

    @Test("A peak marks the highest bar it reaches", arguments: [
        (-39, 0), (-25, 1), (-12, 3), (-1, 6), (0, 7), (6, 7)
    ] as [(Float, Int)])
    func withinRange(db: Float, bar: Int) {
        #expect(VUMeterBar.peakBarIndex(for: powf(10, db / 20)) == bar)
    }
}
