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

    /// Waits for a default change, posted after the window, also on a busy machine.
    private func waitForPosts(_ posted: Posted, count: Int) async throws {
        for _ in 0..<40 where posted.items.count < count {
            try await Task.sleep(for: .milliseconds(50))
        }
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
        notifier.defaultChanged(from: "tv", to: "Speakers", appCount: 2)
        notifier.disconnected("TV", uid: "tv", fallbackName: "Speakers", appCount: 2)
        try await Task.sleep(for: .milliseconds(200))
        #expect(posted.items.map(\.title) == ["Audio Device Disconnected"])
        #expect(posted.items.first?.body == "\"TV\" disconnected. 2 apps switched to Speakers")
    }

    @Test("A default change shortly after a disconnect is not shown")
    func disconnectThenDefaultChange() async throws {
        let posted = Posted()
        let notifier = makeNotifier(posted)
        notifier.disconnected("TV", uid: "tv", fallbackName: "Speakers", appCount: 1)
        notifier.defaultChanged(from: "tv", to: "Speakers", appCount: 1)
        try await Task.sleep(for: .milliseconds(200))
        #expect(posted.items.map(\.title) == ["Audio Device Disconnected"])
        #expect(posted.items.first?.body == "\"TV\" disconnected. 1 app switched to Speakers")
    }

    @Test("A default change on its own is shown")
    func defaultChangeAlone() async throws {
        let posted = Posted()
        let notifier = makeNotifier(posted)
        notifier.defaultChanged(from: "speakers", to: "TV", appCount: 1)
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
        notifier.defaultChanged(from: "tv", to: "Speakers", appCount: 2)
        notifier.disconnected("TV", uid: "tv", fallbackName: "Speakers", appCount: 0)
        try await Task.sleep(for: .milliseconds(200))
        #expect(posted.items.map(\.title) == ["Audio Device Disconnected"])
        #expect(posted.items.first?.body == "\"TV\" disconnected. 2 apps switched to Speakers")
    }

    @Test("A disconnect that finds no app and no pending default change shows nothing")
    func emptyDisconnectAloneShowsNothing() async throws {
        let posted = Posted()
        let notifier = makeNotifier(posted)
        notifier.disconnected("TV", uid: "tv", fallbackName: "Speakers", appCount: 0)
        try await Task.sleep(for: .milliseconds(200))
        #expect(posted.items.isEmpty)
    }

    @Test("An unrelated disconnect cannot take the app count of a default change",
          arguments: [0, 1])
    func unrelatedDisconnect(appCount: Int) async throws {
        let posted = Posted()
        let notifier = makeNotifier(posted)
        notifier.defaultChanged(from: "tv", to: "Speakers", appCount: 2)
        // The two outputs have the same display name.
        notifier.disconnected("TV", uid: "other-tv", fallbackName: "Speakers", appCount: appCount)
        try await waitForPosts(posted, count: appCount == 0 ? 1 : 2)
        withExtendedLifetime(notifier) {}
        let change = "2 apps switched to \"Speakers\""
        let disconnect = "\"TV\" disconnected. 1 app switched to Speakers"
        #expect(posted.items.map(\.body) == (appCount == 0 ? [change] : [disconnect, change]))
    }

    @Test("An unrelated disconnect does not suppress the next default change")
    func unrelatedDisconnectFirst() async throws {
        let posted = Posted()
        let notifier = makeNotifier(posted)
        notifier.disconnected("USB", uid: "usb", fallbackName: "TV", appCount: 1)
        notifier.defaultChanged(from: "tv", to: "Speakers", appCount: 2)
        try await waitForPosts(posted, count: 2)
        withExtendedLifetime(notifier) {}
        #expect(posted.items.map(\.title) == ["Audio Device Disconnected", "Default Audio Device Changed"])
    }

    @Test("Without a previous UID the default change stands on its own")
    func unknownPreviousOutput() async throws {
        let posted = Posted()
        let notifier = makeNotifier(posted)
        notifier.defaultChanged(from: nil, to: "Speakers", appCount: 2)
        notifier.disconnected("TV", uid: "tv", fallbackName: "Speakers", appCount: 0)
        try await waitForPosts(posted, count: 1)
        withExtendedLifetime(notifier) {}
        #expect(posted.items.map(\.title) == ["Default Audio Device Changed"])
    }
}
