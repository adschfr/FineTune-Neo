// FineTune/Views/Settings/Components/ShortcutRecorder.swift
import KeyboardShortcuts
import SwiftUI

/// `KeyboardShortcuts.Recorder` is always 130 points wide, which cuts off the German placeholder.
struct ShortcutRecorder: NSViewRepresentable {
    let action: ShortcutAction
    let registry: ShortcutsRegistry

    func makeNSView(context: Context) -> KeyboardShortcuts.RecorderCocoa {
        let recorder = KeyboardShortcuts.RecorderCocoa(
            for: registry.name(for: action),
            onChange: registry.recordCallback(for: action)
        )
        recorder.validateShortcut = registry.validation(for: action)
        return recorder
    }

    func updateNSView(_ recorder: KeyboardShortcuts.RecorderCocoa, context: Context) {}

    func sizeThatFits(_ proposal: ProposedViewSize, nsView: KeyboardShortcuts.RecorderCocoa, context: Context) -> CGSize? {
        CGSize(width: 170, height: nsView.intrinsicContentSize.height)
    }
}
