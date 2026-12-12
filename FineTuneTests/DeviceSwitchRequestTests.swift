// FineTuneTests/DeviceSwitchRequestTests.swift
// A switch requested while another switch of the same tap is still running.

import Testing
@testable import FineTune

@Suite("DeviceSwitchRequest")
struct DeviceSwitchRequestTests {
    private let speakers = ["speakers"]
    private let airPods = ["airpods"]
    private let tv = ["tv"]

    @Test("Going back during a crossfade stops the crossfade")
    func backDuringCrossfade() {
        #expect(DeviceSwitchRequest.decide(requested: speakers, current: speakers, runningTarget: airPods, runningIsCancellable: true) == .cancelRunning)
    }

    @Test("Any other device during a rebuild waits for the rebuild", arguments: [["speakers"], ["tv"]])
    func duringRebuild(requested: [String]) {
        #expect(DeviceSwitchRequest.decide(requested: requested, current: speakers, runningTarget: airPods, runningIsCancellable: false) == .waitForRunning)
    }

    @Test("The device a running switch moves to is not requested twice", arguments: [true, false])
    func sameTarget(cancellable: Bool) {
        #expect(DeviceSwitchRequest.decide(requested: airPods, current: speakers, runningTarget: airPods, runningIsCancellable: cancellable) == .skip)
    }

    @Test("A third device replaces a running crossfade")
    func thirdDeviceDuringCrossfade() {
        #expect(DeviceSwitchRequest.decide(requested: tv, current: speakers, runningTarget: airPods, runningIsCancellable: true) == .start)
    }
}
