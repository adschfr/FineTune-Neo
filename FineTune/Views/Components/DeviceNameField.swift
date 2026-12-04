// FineTune/Views/Components/DeviceNameField.swift
import AppKit
import SwiftUI

/// "Name" row of the Device Inspector. Return, a click elsewhere and leaving the field
/// save; Escape discards. An empty field or the reset button returns the device to its
/// Core Audio name.
struct DeviceNameField: View {
    let name: String
    let systemName: String
    /// Called with the custom name to store, or nil to go back to `systemName`.
    let onRename: (String?) -> Void

    @State private var text: String
    @State private var savedName: String
    @FocusState private var isFocused: Bool
    @State private var coordinator = ClickOutsideCoordinator()
    @State private var escapeMonitor: Any?
    @State private var editingWindow: NSWindow?
    @State private var globalFrame: CGRect = .zero
    @Environment(PopupTextEntryCoordinator.self) private var textEntry: PopupTextEntryCoordinator?

    init(name: String, systemName: String, onRename: @escaping (String?) -> Void) {
        self.name = name
        self.systemName = systemName
        self.onRename = onRename
        self._text = State(initialValue: name)
        self._savedName = State(initialValue: name)
    }

    var body: some View {
        HStack(spacing: DesignTokens.Spacing.xs) {
            Text("Name")
                .font(DesignTokens.Typography.pickerText)
                .foregroundStyle(DesignTokens.Colors.textSecondary)

            TextField("Name", text: $text, prompt: Text(systemName))
                .textFieldStyle(.plain)
                .font(DesignTokens.Typography.pickerText)
                .foregroundStyle(DesignTokens.Colors.textPrimary)
                .multilineTextAlignment(.trailing)
                .focused($isFocused)
                .onSubmit { isFocused = false }
                .accessibilityLabel("Device name")

            if savedName != systemName {
                Button(action: reset) {
                    Image(systemName: "arrow.uturn.backward")
                        .font(.system(size: 10))
                        .foregroundStyle(DesignTokens.Colors.textSecondary)
                }
                .buttonStyle(.plain)
                .help("Reset to \"\(systemName)\"")
                .accessibilityLabel("Reset name")
            }
        }
        .background {
            GeometryReader { geo in
                Color.clear.preference(key: NameFieldFrameKey.self, value: geo.frame(in: .global))
            }
        }
        .onPreferenceChange(NameFieldFrameKey.self) { globalFrame = $0 }
        .onChange(of: name) { _, newName in
            savedName = newName
            if !isFocused { text = newName }
        }
        .onChange(of: isFocused) { _, focused in
            if focused { beginEditing() } else { endEditing() }
        }
        .onDisappear { endEditing() }
        // Closing the popup from the keyboard leaves the focus on the field.
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.didResignKeyNotification)) { notification in
            guard let window = editingWindow, notification.object as? NSWindow === window else { return }
            isFocused = false
            endEditing()
        }
    }

    private func beginEditing() {
        coordinator.install(excludingFrame: screenFrame(from: globalFrame)) {
            isFocused = false
        }
        let window = NSApp.keyWindow
        editingWindow = window
        // The popup's Escape shortcut would close the inspector before the field sees the key.
        let escapeKeyCode: UInt16 = 53
        escapeMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak window] event in
            guard event.keyCode == escapeKeyCode, event.window === window else { return event }
            MainActor.assumeIsolated {
                text = savedName
                isFocused = false
            }
            return nil
        }
    }

    private func endEditing() {
        guard escapeMonitor != nil else { return }
        coordinator.removeMonitors()
        if let escapeMonitor { NSEvent.removeMonitor(escapeMonitor) }
        escapeMonitor = nil
        editingWindow = nil
        save(DeviceCustomName.normalized(text, systemName: systemName))
        // Hand the keyboard back to the popup, as the other inline fields do.
        textEntry?.navRestoreNonce += 1
    }

    private func reset() {
        text = systemName
        if isFocused {
            isFocused = false
        } else {
            save(nil)
        }
    }

    private func save(_ custom: String?) {
        let shown = custom ?? systemName
        text = shown
        guard shown != savedName else { return }
        savedName = shown
        onRename(custom)
    }
}

private struct NameFieldFrameKey: PreferenceKey {
    static let defaultValue: CGRect = .zero
    static func reduce(value: inout CGRect, nextValue: () -> CGRect) {
        value = nextValue()
    }
}

// MARK: - Previews

#Preview("DeviceNameField") {
    ComponentPreviewContainer {
        VStack(spacing: DesignTokens.Spacing.sm) {
            DeviceNameField(name: "Living Room TV", systemName: "TV Audio", onRename: { _ in })
            DeviceNameField(name: "TV Audio", systemName: "TV Audio", onRename: { _ in })
        }
    }
}
