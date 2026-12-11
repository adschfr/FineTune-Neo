// FineTuneTests/DeviceChangeNotifierTests.swift
import Foundation
import Testing
@testable import FineTune

@MainActor
@Suite("Output notifications")
struct DeviceChangeNotifierTests {
    private final class Posted {
        var items: [(title: String, body: String)] = []
    }

    private func makeNotifier(_ posted: Posted) -> DeviceChangeNotifier {
        DeviceChangeNotifier(window: .milliseconds(50)) { _, title, body in
            posted.items.append((title, body))
        }
    }

    @Test("A default change shortly before a disconnect shows only the disconnect")
    func defaultChangeThenDisconnect() async throws {
        let posted = Posted()
        let notifier = makeNotifier(posted)
        notifier.defaultChanged(to: "Speakers", appCount: 2)
        notifier.disconnected("TV", fallbackName: "Speakers", appCount: 2)
        try await Task.sleep(for: .milliseconds(200))
        #expect(posted.items.map(\.title) == ["Audio Device Disconnected"])
        #expect(posted.items.first?.body == "\"TV\" disconnected. 2 apps switched to Speakers")
    }

    @Test("A default change shortly after a disconnect is not shown")
    func disconnectThenDefaultChange() async throws {
        let posted = Posted()
        let notifier = makeNotifier(posted)
        notifier.disconnected("TV", fallbackName: "Speakers", appCount: 1)
        notifier.defaultChanged(to: "Speakers", appCount: 1)
        try await Task.sleep(for: .milliseconds(200))
        #expect(posted.items.map(\.title) == ["Audio Device Disconnected"])
        #expect(posted.items.first?.body == "\"TV\" disconnected. 1 app switched to Speakers")
    }

    @Test("A default change on its own is shown")
    func defaultChangeAlone() async throws {
        let posted = Posted()
        let notifier = makeNotifier(posted)
        notifier.defaultChanged(to: "TV", appCount: 1)
        for _ in 0..<40 where posted.items.isEmpty {
            try await Task.sleep(for: .milliseconds(50))
        }
        withExtendedLifetime(notifier) {}
        #expect(posted.items.map(\.title) == ["Default Audio Device Changed"])
        #expect(posted.items.first?.body == "1 app switched to \"TV\"")
    }

    @Test("A disconnect that finds no app left shows the pending default change as the disconnect")
    func emptyDisconnectTakesPendingDefaultChange() async throws {
        let posted = Posted()
        let notifier = makeNotifier(posted)
        notifier.defaultChanged(to: "Speakers", appCount: 2)
        notifier.disconnected("TV", fallbackName: "Speakers", appCount: 0)
        try await Task.sleep(for: .milliseconds(200))
        #expect(posted.items.map(\.title) == ["Audio Device Disconnected"])
        #expect(posted.items.first?.body == "\"TV\" disconnected. 2 apps switched to Speakers")
    }

    @Test("A disconnect that finds no app and no pending default change shows nothing")
    func emptyDisconnectAloneShowsNothing() async throws {
        let posted = Posted()
        let notifier = makeNotifier(posted)
        notifier.disconnected("TV", fallbackName: "Speakers", appCount: 0)
        try await Task.sleep(for: .milliseconds(200))
        #expect(posted.items.isEmpty)
    }
}
