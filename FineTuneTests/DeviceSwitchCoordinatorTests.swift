// FineTuneTests/DeviceSwitchCoordinatorTests.swift
import XCTest
@testable import FineTune

nonisolated final class DeviceSwitchCoordinatorTests: XCTestCase {
    private enum Pause { case fading, rebuilding, promoted }

    /// The first operation parks at a known phase. Requests arrive on the same actor
    /// before it resumes, including a request after promotion but before task completion.
    @MainActor private final class Tap {
        let switches = DeviceSwitchCoordinator()
        var current = "A"
        var moves: [String] = []
        var gate: CheckedContinuation<Void, Never>?
        var entered = 0
        var inFlight = false
        var tasks: [Task<Void, Error>] = []

        func request(_ uid: String?, pause: Pause? = nil) async {
            tasks.append(Task { @MainActor in
                self.entered += 1
                try await self.switches.run(to: uid.map { [$0] }) {
                    XCTAssertFalse(self.inFlight, "The previous task still owns the secondary tap")
                    self.inFlight = true
                    defer { self.inFlight = false }
                    guard let uid else {
                        self.moves.append("refresh on " + self.current)
                        return
                    }
                    guard self.current != uid else { return }
                    self.moves.append(uid)
                    if pause == .rebuilding { try self.switches.beginRebuild() }
                    if pause == .promoted || pause == .rebuilding { self.current = uid }
                    if pause != nil {
                        await withCheckedContinuation { self.gate = $0 }
                    }
                    if pause != .promoted {
                        try Task.checkCancellation()
                        self.current = uid
                    }
                }
            })
            // The turn that raises entered also registers the request with the coordinator.
            let reached = await waitUntil { self.entered == self.tasks.count && (pause == nil || self.gate != nil) }
            XCTAssertTrue(reached, "The request did not reach its suspension point")
        }

        func finish() async throws {
            gate?.resume()
            gate = nil
            for task in tasks { try await task.value }
            XCTAssertFalse(switches.isBusy, "A silent tap must be able to suspend")
        }
    }

    @MainActor private func check(_ pause: Pause, _ later: [String], _ expected: String, _ moves: [String]) async throws {
        let tap = Tap()
        await tap.request("B", pause: pause)
        for uid in later { await tap.request(uid) }
        try await tap.finish()
        XCTAssertEqual(tap.current, expected)
        XCTAssertEqual(tap.moves, moves)
    }

    @MainActor func testNormalFade() async throws { try await check(.fading, [], "B", ["B"]) }
    @MainActor func testBackDuringFade() async throws { try await check(.fading, ["A"], "A", ["B"]) }
    @MainActor func testBackAfterPromotion() async throws { try await check(.promoted, ["A"], "A", ["B", "A"]) }
    @MainActor func testBackThenSameTarget() async throws { try await check(.fading, ["A", "B"], "B", ["B", "B"]) }
    @MainActor func testReplaceFade() async throws { try await check(.fading, ["C"], "C", ["B", "C"]) }
    @MainActor func testBackDuringRebuild() async throws { try await check(.rebuilding, ["A"], "A", ["B", "A"]) }
    @MainActor func testWaitForRebuild() async throws { try await check(.rebuilding, ["C"], "C", ["B", "C"]) }
    @MainActor func testSupersedeWaiter() async throws { try await check(.rebuilding, ["C", "B"], "B", ["B"]) }
    @MainActor func testDuplicateTarget() async throws { try await check(.fading, ["B"], "B", ["B"]) }

    @MainActor func testSourceRefreshUsesNewOutput() async throws {
        let tap = Tap()
        await tap.request("B", pause: .fading)
        await tap.request(nil)
        try await tap.finish()
        XCTAssertEqual(tap.moves, ["B", "refresh on B"])
    }

    @MainActor func testRefreshDoesNotReplaceNewerRouting() async throws {
        let tap = Tap()
        await tap.request("B", pause: .rebuilding)
        await tap.request(nil)
        await tap.request("C")
        try await tap.finish()
        XCTAssertEqual(tap.moves, ["B", "C"])
    }

    @MainActor func testInvalidationDropsWaiters() async throws {
        let tap = Tap()
        await tap.request("B", pause: .rebuilding)
        await tap.request("C")
        tap.switches.invalidate()
        try await tap.finish()
        XCTAssertEqual(tap.moves, ["B"])
    }

    @MainActor func testFailureReleasesTask() async throws {
        struct Failure: Error {}
        let switches = DeviceSwitchCoordinator()
        do {
            try await switches.run(to: ["B"]) {
                try switches.beginRebuild()
                throw Failure()
            }
            XCTFail("Expected failure")
        } catch is Failure {}
        XCTAssertFalse(switches.isBusy)
    }
}
