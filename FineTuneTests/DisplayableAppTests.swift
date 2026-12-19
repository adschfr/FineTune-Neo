// FineTuneTests/DisplayableAppTests.swift
import AppKit
import Testing
@testable import FineTune

@MainActor
@Suite("Popup rows of apps")
struct DisplayableAppTests {
    private let first = AudioApp(id: 501, processObjectIDs: [], name: "Player", icon: NSImage(), bundleID: "com.test.player")
    private let second = AudioApp(id: 502, processObjectIDs: [], name: "Player", icon: NSImage(), bundleID: "com.test.player")

    @Test("Keyboard focus follows a pin only when one instance starts")
    func startedRow() {
        let id = first.persistenceIdentifier
        #expect(DisplayableApp.startedRow(for: id, in: [.active(first)]) == DisplayableApp.active(first).id)
        #expect(DisplayableApp.startedRow(for: id, in: [.active(first), .active(second)]) == nil)
        #expect(DisplayableApp.startedRow(for: id, in: []) == nil)
    }

    @Test("The EQ follows a single pin through play, pause and restart")
    func pinnedEQ() {
        let id = first.persistenceIdentifier
        let idle = DisplayableApp.pinnedInactive(.init(persistenceIdentifier: id, displayName: "Player", bundleID: first.bundleID))
        let playing = DisplayableApp.active(first)
        #expect(idle.eqRow(in: [playing])?.id == playing.id)
        #expect(playing.eqRow(in: [idle])?.id == id)
        #expect(idle.eqRow(in: [.active(second)])?.id == DisplayableApp.active(second).id)
    }

    @Test("The first frame of a replacement row already has the open EQ")
    func firstFrame() throws {
        let idle = DisplayableApp.pinnedInactive(.init(
            persistenceIdentifier: first.persistenceIdentifier, displayName: "Player", bundleID: first.bundleID
        ))
        let playing = DisplayableApp.active(first)
        var selected = idle
        for row in [playing, idle, playing, idle] {
            let initial = try #require(selected.eqRow(in: [row]))
            #expect(initial.id == row.id)
            #expect(initial.eqRow(in: [row])?.id == initial.id)
            selected = initial
        }
    }

    @Test("The EQ does not jump to another process or reopen a removed row")
    func ambiguousEQ() {
        let playing = DisplayableApp.active(first)
        let both = [playing, DisplayableApp.active(second)]
        let idle = DisplayableApp.pinnedInactive(.init(
            persistenceIdentifier: first.persistenceIdentifier, displayName: "Player", bundleID: first.bundleID
        ))
        #expect(idle.eqRow(in: both) == nil)
        #expect(playing.eqRow(in: both)?.id == playing.id)
        #expect(playing.eqRow(in: [.active(second)]) == nil)
        #expect(playing.eqRow(in: []) == nil)
    }

    @Test("Two instances of one app get different row IDs")
    func instancesHaveOwnRows() {
        #expect(DisplayableApp.active(first).id != DisplayableApp.active(second).id)
    }

    @Test("A row ID finds its own instance")
    func rowFindsItsInstance() {
        let id = DisplayableApp.active(second).id
        #expect(DisplayableApp.activeApp(withID: id, in: [first, second])?.id == second.id)
    }
}
