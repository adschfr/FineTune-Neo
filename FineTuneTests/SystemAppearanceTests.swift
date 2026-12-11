// FineTuneTests/SystemAppearanceTests.swift
import SwiftUI
import Testing
@testable import FineTune

@MainActor
@Suite("System appearance")
struct SystemAppearanceTests {
    @Test("System mode follows the mirrored system appearance")
    func systemModeFollowsMirror() {
        let mirror = SystemAppearance.shared
        let original = mirror.isDark
        defer { mirror.isDark = original }

        mirror.isDark = !original
        #expect(AppearancePreference.system.swiftUIColorScheme == (original ? .light : .dark))
    }
}
