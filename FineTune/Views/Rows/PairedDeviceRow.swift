// FineTune/Views/Rows/PairedDeviceRow.swift
import SwiftUI

/// A row for a paired-but-disconnected Bluetooth device.
/// Shows device icon, name, and a Connect button or spinner while connecting.
struct PairedDeviceRow: View {
    let device: PairedBluetoothDevice
    let isConnecting: Bool
    let errorMessage: String?
    let onConnect: () -> Void

    var editing = false
    var hidden = false
    var toggleVisibility: (() -> Void)?

    var body: some View {
        HStack(spacing: DesignTokens.Spacing.sm) {
            if editing, let toggleVisibility {
                connectionLabel
                    .frame(minHeight: DesignTokens.Dimensions.rowContentHeight)
                DeviceVisibilityButton(isHidden: hidden, action: toggleVisibility)
                    .accessibilityLabel(hidden ? "Show \(device.name)" : "Hide \(device.name)")
                    .help(hidden ? "Show in Paired" : "Hide from Paired")
                    .padding(.trailing, DesignTokens.Spacing.sm + DesignTokens.Dimensions.minTouchTarget)
            } else {
                Button(action: onConnect) {
                    connectionLabel
                        .frame(maxWidth: .infinity, minHeight: DesignTokens.Dimensions.rowContentHeight)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .disabled(isConnecting)
                .accessibilityLabel(isConnecting ? "Connecting to \(device.name)" : "Connect to \(device.name)")
            }
        }
        .opacity(hidden ? 0.5 : 1)
        .hoverableRow()
        .contextMenu {
            if let toggleVisibility {
                Button(hidden ? "Show in Paired" : "Hide from Paired", systemImage: hidden ? "eye" : "eye.slash",
                       action: toggleVisibility)
            }
        }
    }

    private var connectionLabel: some View {
        HStack(spacing: DesignTokens.Spacing.sm) {
            // DeviceBadge in unselected state — matches DeviceRow's leading
            // element so the name column stays aligned across paired and
            // connected device rows. Connect-in-progress dims the badge.
            DeviceBadge(icon: device.icon, isSelected: false)
                .opacity(isConnecting ? 0.5 : 1.0)

            Text(device.name)
                .font(DesignTokens.Typography.rowName)
                .foregroundStyle(isConnecting
                    ? DesignTokens.Colors.textSecondary
                    : DesignTokens.Colors.textPrimary)
                .lineLimit(1)
                .frame(maxWidth: .infinity, alignment: .leading)

            // Inline error (between name and button)
            if let error = errorMessage {
                Label(error, systemImage: "exclamationmark.triangle.fill")
                    .font(DesignTokens.Typography.caption)
                    .foregroundStyle(DesignTokens.Colors.textTertiary)
                    .lineLimit(1)
                    .fixedSize()
            }

            if isConnecting {
                ProgressView()
                    .controlSize(.small)
                    .frame(
                        minWidth: DesignTokens.Dimensions.minTouchTarget,
                        minHeight: DesignTokens.Dimensions.minTouchTarget
                    )
            } else if !editing {
                Text("Connect")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(DesignTokens.Colors.textPrimary)
                    .padding(.horizontal, DesignTokens.Spacing.sm)
                    .padding(.vertical, DesignTokens.Spacing.xxs + 1)
                    .background(
                        RoundedRectangle(cornerRadius: DesignTokens.Dimensions.buttonRadius)
                            .fill(.regularMaterial)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: DesignTokens.Dimensions.buttonRadius)
                            .strokeBorder(DesignTokens.Colors.glassRowBorder, lineWidth: 0.5)
                    )
            }
        }
    }
}

// MARK: - Previews

#Preview("Paired Device Row") {
    PreviewContainer {
        VStack(spacing: DesignTokens.Spacing.xs) {
            PairedDeviceRow(
                device: MockData.samplePairedDevices[0],
                isConnecting: false,
                errorMessage: nil,
                onConnect: {}
            )
            PairedDeviceRow(
                device: MockData.samplePairedDevices[1],
                isConnecting: true,
                errorMessage: nil,
                onConnect: {}
            )
            PairedDeviceRow(
                device: MockData.samplePairedDevices[0],
                isConnecting: false,
                errorMessage: "Connection timed out",
                onConnect: {}
            )
        }
    }
}
