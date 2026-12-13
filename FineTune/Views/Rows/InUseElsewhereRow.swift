// FineTune/Views/Rows/InUseElsewhereRow.swift
import SwiftUI

/// A row for a Bluetooth output that is connected but owned by another device, e.g. AirPods
/// the phone took over. macOS hides such an output, so it is not in the device list.
/// Clicking the row takes it back and makes it the default output, as picking it in the
/// Sound menu does (see `AudioEngine.useOutputInUseElsewhere`).
struct InUseElsewhereRow: View {
    let device: AudioDevice
    let isClaiming: Bool
    let onUse: () -> Void

    var body: some View {
        Button(action: onUse) {
            HStack(spacing: DesignTokens.Spacing.sm) {
                DeviceBadge(icon: device.icon, isSelected: false)
                    .opacity(isClaiming ? 0.5 : 0.7)

                VStack(alignment: .leading, spacing: 1) {
                    Text(device.name)
                        .font(DesignTokens.Typography.rowName)
                        .foregroundStyle(DesignTokens.Colors.textSecondary)
                        .lineLimit(1)
                    Text(isClaiming ? "Switching to this Mac…" : "In use by another device")
                        .font(DesignTokens.Typography.rowSubtitle)
                        .foregroundStyle(DesignTokens.Colors.rowSubtitle)
                        .lineLimit(1)
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                if isClaiming {
                    ProgressView()
                        .controlSize(.small)
                        .frame(
                            minWidth: DesignTokens.Dimensions.minTouchTarget,
                            minHeight: DesignTokens.Dimensions.minTouchTarget
                        )
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(isClaiming)
        .frame(height: DesignTokens.Dimensions.rowContentHeight)
        .hoverableRow()
        .help("Play on \(device.name) on this Mac")
        .accessibilityLabel("\(device.name), in use by another device")
        .accessibilityHint("Switches \(device.name) to this Mac")
    }
}
