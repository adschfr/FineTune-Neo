// FineTuneTests/DisplayableAppTests.swift
import AppKit
import Testing
@testable import FineTune

@MainActor
@Suite("Popup rows of apps")
struct DisplayableAppTests {
    private let first = AudioApp(id: 501, processObjectIDs: [], name: "Player", icon: NSImage(), bundleID: "com.test.player")
    private let second = AudioApp(id: 502, processObjectIDs: [], name: "Player", icon: NSImage(), bundleID: "com.test.player")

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
