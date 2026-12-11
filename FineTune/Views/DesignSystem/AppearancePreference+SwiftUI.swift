// FineTune/Views/DesignSystem/AppearancePreference+SwiftUI.swift
import SwiftUI
import AppKit

extension AppearancePreference {
    /// `.system` resolves concrete because `.preferredColorScheme(nil)` doesn't
    /// re-propagate after a previously-locked value (HwS forum 23260, Apple
    /// Forums 658818). Reading `SystemAppearance` makes views redraw on a system flip.
    @MainActor
    var swiftUIColorScheme: ColorScheme? {
        switch self {
        case .system:
            return SystemAppearance.shared.isDark ? .dark : .light
        case .light: return .light
        case .dark: return .dark
        }
    }
}
