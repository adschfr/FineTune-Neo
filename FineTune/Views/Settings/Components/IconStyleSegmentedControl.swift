// FineTune/Views/Settings/Components/IconStyleSegmentedControl.swift
import AppKit
import SwiftUI

/// Compact segmented selector for `MenuBarIconStyle`. Lifted out of the
/// previous `SettingsIconPickerRow` so it can drop into a `CardRow`'s
/// trailing slot without dragging row chrome along with it.
@MainActor
struct IconStyleSegmentedControl: View {
    @Binding var selection: MenuBarIconStyle

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        HStack(spacing: 4) {
            ForEach(MenuBarIconStyle.allCases) { style in
                IconOption(style: style, isSelected: selection == style) {
                    withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.15)) {
                        selection = style
                    }
                }
            }
        }
    }
}

private struct IconOption: View {
    let style: MenuBarIconStyle
    let isSelected: Bool
    let onSelect: () -> Void

    var body: some View {
        Button(action: onSelect) {
            Group {
                if let symbol = style.systemSymbolName {
                    Image(systemName: symbol)
                        .font(.system(size: 14))
                } else if let neo = previewImage {
                    Image(nsImage: neo)
                        .renderingMode(.template)
                }
            }
            .foregroundStyle(isSelected ? DesignTokens.Colors.accentPrimary : DesignTokens.Colors.textSecondary)
            // Neo + Device is wider than one glyph; its segment shows it at its real size.
            .frame(width: style == .neoDevice ? 48 : 30, height: 30)
            .contentShape(Rectangle())
            .background {
                RoundedRectangle(cornerRadius: 6)
                    .fill(isSelected ? DesignTokens.Colors.accentPrimary.opacity(0.15) : Color.clear)
            }
            .overlay {
                RoundedRectangle(cornerRadius: 6)
                    .stroke(isSelected ? DesignTokens.Colors.accentPrimary : Color.clear, lineWidth: 1.5)
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel(style.accessibilityName)
    }

    /// Neo + Device without the room its menu bar icon keeps for wider devices.
    private var previewImage: NSImage? {
        guard style != .neoDevice else {
            return MenuBarIconImage.neoDeviceImage(symbol: MenuBarIconStyle.defaultDeviceSymbol, fitted: true, accessibilityDescription: style.accessibilityName)
        }
        return MenuBarIconState.baseline(style: style, volume: 1, muted: false).image.nsImage()
    }
}

// MARK: - Previews

#Preview("Icon Style Segmented Control") {
    VStack(spacing: 16) {
        IconStyleSegmentedControl(selection: .constant(.default))
        IconStyleSegmentedControl(selection: .constant(.speaker))
        IconStyleSegmentedControl(selection: .constant(.equalizer))
    }
    .padding()
    .frame(width: 300)
    .darkGlassBackground()
    .environment(\.colorScheme, .dark)
}
