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
