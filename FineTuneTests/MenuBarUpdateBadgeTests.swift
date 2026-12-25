// FineTuneTests/MenuBarUpdateBadgeTests.swift
import AppKit
import Testing
@testable import FineTune

@MainActor
@Suite("Menu bar update badge")
struct MenuBarUpdateBadgeTests {
    private let button = NSButton(frame: NSRect(x: 0, y: 0, width: 64, height: 24))

    private var badges: [NSView] { button.subviews.filter { $0 is MenuBarUpdateBadge } }

    @Test("The dot shows once while an update is available and leaves with it")
    func showsAndClears() {
        MenuBarUpdateBadge.update(on: button, version: "2026.12.5")
        MenuBarUpdateBadge.update(on: button, version: "2026.12.6")
        #expect(badges.count == 1)
        #expect(button.toolTip == "Update to 2026.12.6 available")

        MenuBarUpdateBadge.update(on: button, version: nil)
        #expect(badges.isEmpty)
        #expect(button.toolTip == nil)
    }

    @Test("While an app is shared the dot is red and says so")
    func sharingComesFirst() throws {
        MenuBarUpdateBadge.update(on: button, version: "2026.12.5", sharedApp: "Player")
        #expect(try #require(badges.first as? MenuBarUpdateBadge).color == .systemRed)
        #expect(button.toolTip == "Sharing audio from Player")

        MenuBarUpdateBadge.update(on: button, version: "2026.12.5")
        #expect(try #require(badges.first as? MenuBarUpdateBadge).color == .systemBlue)
        #expect(button.toolTip == "Update to 2026.12.5 available")
    }

    @Test("The dot follows the right edge of the icon")
    func followsTheIconWidth() throws {
        for width: CGFloat in [24, 47, 24] {
            button.image = NSImage(size: NSSize(width: width, height: 18))
            MenuBarUpdateBadge.update(on: button, version: "2026.12.5")
            button.layoutSubtreeIfNeeded()
            let frame = try #require(badges.first).frame
            #expect(abs(frame.midX - (button.bounds.midX + width / 2 + 2)) <= 0.5)
            #expect(button.bounds.contains(frame))
        }
    }
}
