// FineTune/Views/Components/AutoEQPicker.swift
import SwiftUI

/// Icon-only button that opens a popover for selecting AutoEQ headphone correction profiles.
/// Follows the same pattern as the EQ toggle button in `AppRowControls`.
struct AutoEQPicker: View {
    let profileManager: AutoEQProfileManager
    let profileName: String?
    let selection: AutoEQSelection?
    let favoriteIDs: Set<String>
    let onSelect: (AutoEQProfile?) -> Void
    let onImport: () -> Void
    let onToggleFavorite: (String) -> Void
    let importError: String?
    var isCorrectionEnabled: Bool = false
    var onCorrectionToggle: ((Bool) -> Void)?
    var preampEnabled: Bool = true
    var onPreampToggle: (() -> Void)?
    /// Headphones with a noise control: the button shows the current mode instead of the
    /// wand, and opens a menu of the modes with AutoEQ last.
    var listeningMode: ListeningModeControl?

    @State private var isExpanded = false
    @State private var isButtonHovered = false

    @Environment(\.appearancePreference) private var appearancePreference

    // MARK: - Layout Constants

    private let popoverWidth: CGFloat = 260

    // MARK: - Computed

    private var iconColor: Color {
        if isExpanded {
            return DesignTokens.Colors.accentPrimary
        } else if selection != nil || profileName != nil {
            // Dim when profile assigned but correction disabled
            return isCorrectionEnabled
                ? DesignTokens.Colors.accentPrimary
                : DesignTokens.Colors.interactiveDefault
        } else if isButtonHovered {
            return DesignTokens.Colors.interactiveHover
        }
        return DesignTokens.Colors.interactiveDefault
    }

    // MARK: - Body

    var body: some View {
        triggerButton
            .background(
                PopoverHost(
                    isPresented: $isExpanded,
                    preferredColorScheme: appearancePreference.swiftUIColorScheme,
                    nsAppearance: appearancePreference.nsAppearance
                ) {
                    popoverContent
                }
            )
    }

    // MARK: - Trigger Button

    @ViewBuilder
    private var triggerButton: some View {
        if let listeningMode {
            listeningModeButton(listeningMode)
        } else {
            wandButton
        }
    }

    private func listeningModeButton(_ control: ListeningModeControl) -> some View {
        Button {
            ListeningModeMenu.show(control, autoEQ: .init(
                profileName: profileName,
                isEnabled: isCorrectionEnabled,
                open: {
                    withAnimation(.snappy(duration: 0.2)) {
                        isExpanded = true
                    }
                }
            ))
        } label: {
            // Accent only while the AutoEQ panel is open: the mode glyph does not show
            // whether a profile is on, the line under the name does.
            ListeningModeGlyph(
                mode: control.mode,
                color: isExpanded
                    ? DesignTokens.Colors.accentPrimary
                    : (isButtonHovered ? DesignTokens.Colors.interactiveHover : DesignTokens.Colors.interactiveDefault)
            )
        }
        .buttonStyle(.plain)
        .onHover { isButtonHovered = $0 }
        .listeningModeHelp(control.mode)
        .animation(DesignTokens.Animation.hover, value: isButtonHovered)
    }

    private var wandButton: some View {
        Button {
            withAnimation(.snappy(duration: 0.2)) {
                isExpanded.toggle()
            }
        } label: {
            Image(systemName: "wand.and.sparkles")
                .font(.system(size: 16))
                .symbolRenderingMode(.hierarchical)
                .foregroundStyle(iconColor)
                .frame(
                    minWidth: DesignTokens.Dimensions.minTouchTarget,
                    minHeight: DesignTokens.Dimensions.minTouchTarget
                )
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { isButtonHovered = $0 }
        .help(isExpanded ? "Close AutoEQ" : "AutoEQ correction")
        .animation(DesignTokens.Animation.hover, value: isButtonHovered)
    }

    // MARK: - Popover Content

    private var popoverContent: some View {
        VStack(spacing: 0) {
            AutoEQSearchPanel(
                profileManager: profileManager,
                favoriteIDs: favoriteIDs,
                selectedProfileID: selection?.profileID,
                onSelect: { profile in
                    onSelect(profile)
                    withAnimation(.easeOut(duration: 0.15)) {
                        isExpanded = false
                    }
                },
                onDismiss: {
                    withAnimation(.easeOut(duration: 0.15)) {
                        isExpanded = false
                    }
                },
                onImport: {
                    isExpanded = false
                    onImport()
                },
                onToggleFavorite: onToggleFavorite,
                importErrorMessage: importError,
                isCorrectionEnabled: isCorrectionEnabled,
                onCorrectionToggle: onCorrectionToggle,
                preampEnabled: preampEnabled,
                onPreampToggle: onPreampToggle
            )
        }
        .frame(width: popoverWidth)
        .background(
            VisualEffectBackground(material: .menu, blendingMode: .behindWindow)
                .clipShape(RoundedRectangle(cornerRadius: 8))
        )
        .overlay {
            RoundedRectangle(cornerRadius: 8)
                .strokeBorder(DesignTokens.Colors.glassBorder, lineWidth: 0.5)
        }
    }
}
