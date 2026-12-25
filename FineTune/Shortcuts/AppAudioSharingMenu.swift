// FineTune/Shortcuts/AppAudioSharingMenu.swift
import AppKit

/// Asks at the pointer which app to share. Used when it is not clear which one is meant.
@MainActor
final class AppAudioSharingMenu: NSObject {
    private var choice: AudioApp?

    /// Blocks until the menu closes. nil when nothing was chosen.
    static func choose(from apps: [AudioApp]) -> AudioApp? {
        let target = AppAudioSharingMenu()
        let menu = NSMenu()
        menu.addItem(.sectionHeader(title: String(localized: ShortcutAction.shareAppAudio.displayName)))
        for app in apps {
            let item = NSMenuItem(title: app.name, action: #selector(pick(_:)), keyEquivalent: "")
            item.target = target
            item.representedObject = app
            let icon = app.icon.copy() as? NSImage
            icon?.size = NSSize(width: 16, height: 16)
            item.image = icon
            menu.addItem(item)
        }
        menu.popUp(positioning: nil, at: NSEvent.mouseLocation, in: nil)
        return target.choice
    }

    @objc private func pick(_ item: NSMenuItem) {
        choice = item.representedObject as? AudioApp
    }
}
