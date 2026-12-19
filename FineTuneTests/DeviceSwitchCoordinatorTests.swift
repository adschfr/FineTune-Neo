// FineTuneTests/DeviceSwitchCoordinatorTests.swift
import Testing
@testable import FineTune

@Suite("Routing queue")
@MainActor
struct RoutingQueueTests {
    @Test func onlyAdjacentWaitingDefaultPassesMerge() async {
        let queue = RoutingQueue()
        var moves: [String] = []
        queue.enqueue(followsDefault: true) { moves.append("first") }
        queue.enqueue(followsDefault: true) { Issue.record("Duplicate pass") }
        queue.enqueue { moves.append("disconnect") }
        queue.enqueue(followsDefault: true) {
            moves.append("second")
            queue.enqueue(followsDefault: true) { moves.append("during") }
        }
        queue.enqueue(followsDefault: true) { Issue.record("Duplicate pass") }
        await queue.drain()
        #expect(moves == ["first", "disconnect", "second", "during"])
    }
}

@Suite("Tap device switches")
@MainActor
struct DeviceSwitchCoordinatorTests {
    @Test func routeWaitsForFormatRebuild() async throws {
        let tap = Tap()
        tap.entered += 1
        tap.tasks.append(Task { @MainActor in
            try await tap.switches.rebuild {
                await withCheckedContinuation { tap.gate = $0 }
                try Task.checkCancellation()
                tap.moves.append("format")
            }
        })
        let started = await waitUntil { tap.gate != nil }
        #expect(started)
        await tap.request("B")
        try await tap.finish()
        #expect(tap.moves == ["format", "B"])
    }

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
                    #expect(!self.inFlight, "The previous task still owns the secondary tap")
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
            #expect(reached, "The request did not reach its suspension point")
        }

        func finish() async throws {
            gate?.resume()
            gate = nil
            for task in tasks { try await task.value }
            #expect(!switches.isBusy, "A silent tap must be able to suspend")
        }
    }

    private func check(_ pause: Pause, _ later: [String], _ expected: String, _ moves: [String]) async throws {
        let tap = Tap()
        await tap.request("B", pause: pause)
        for uid in later { await tap.request(uid) }
        try await tap.finish()
        #expect(tap.current == expected)
        #expect(tap.moves == moves)
    }

    @Test func normalFade() async throws { try await check(.fading, [], "B", ["B"]) }
    @Test func backDuringFade() async throws { try await check(.fading, ["A"], "A", ["B"]) }
    @Test func backAfterPromotion() async throws { try await check(.promoted, ["A"], "A", ["B", "A"]) }
    @Test func backThenSameTarget() async throws { try await check(.fading, ["A", "B"], "B", ["B", "B"]) }
    @Test func replaceFade() async throws { try await check(.fading, ["C"], "C", ["B", "C"]) }
    @Test func backDuringRebuild() async throws { try await check(.rebuilding, ["A"], "A", ["B", "A"]) }
    @Test func waitForRebuild() async throws { try await check(.rebuilding, ["C"], "C", ["B", "C"]) }
    @Test func supersedeWaiter() async throws { try await check(.rebuilding, ["C", "B"], "B", ["B"]) }
    @Test func duplicateTarget() async throws { try await check(.fading, ["B"], "B", ["B"]) }

    @Test func sourceRefreshUsesNewOutput() async throws {
        let tap = Tap()
        await tap.request("B", pause: .fading)
        await tap.request(nil)
        try await tap.finish()
        #expect(tap.moves == ["B", "refresh on B"])
    }

    @Test func refreshDoesNotReplaceNewerRouting() async throws {
        let tap = Tap()
        await tap.request("B", pause: .rebuilding)
        await tap.request(nil)
        await tap.request("C")
        try await tap.finish()
        #expect(tap.moves == ["B", "C"])
    }

    @Test func refreshFollowsWaitingRoute() async throws {
        let tap = Tap()
        await tap.request("B", pause: .rebuilding)
        await tap.request("C")
        await tap.request(nil)
        try await tap.finish()
        #expect(tap.moves == ["B", "C", "refresh on C"])
    }

    @Test func invalidationDropsWaiters() async throws {
        let tap = Tap()
        await tap.request("B", pause: .rebuilding)
        await tap.request("C")
        tap.switches.invalidate()
        try await tap.finish()
        #expect(tap.moves == ["B"])
    }

    @Test func failureReleasesTask() async throws {
        struct Failure: Error {}
        let switches = DeviceSwitchCoordinator()
        do {
            try await switches.run(to: ["B"]) {
                try switches.beginRebuild()
                throw Failure()
            }
            Issue.record("Expected failure")
        } catch is Failure {}
        #expect(!switches.isBusy)
    }
}
