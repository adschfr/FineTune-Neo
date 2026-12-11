// FineTune/Views/DesignSystem/SystemAppearance.swift
import AppKit
import Observation

/// Mirrors `NSApp.effectiveAppearance`, so views in System mode redraw when macOS switches
/// between light and dark.
@MainActor
@Observable
final class SystemAppearance {
    static let shared = SystemAppearance()

    var isDark: Bool

    @ObservationIgnored private var observation: NSKeyValueObservation?

    private init() {
        isDark = Self.isDark(NSApp.effectiveAppearance)
        observation = NSApp.observe(\.effectiveAppearance, options: [.new]) { [weak self] _, _ in
            MainActor.assumeIsolated {
                self?.isDark = Self.isDark(NSApp.effectiveAppearance)
            }
        }
    }

    private static func isDark(_ appearance: NSAppearance) -> Bool {
        appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
    }
}
