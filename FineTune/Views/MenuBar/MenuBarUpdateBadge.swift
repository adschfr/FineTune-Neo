// FineTune/Views/MenuBar/MenuBarUpdateBadge.swift
import AppKit

/// The dot on the menu bar icon: red while an app's audio is shared, blue while an update is
/// available. It lies over the icon: the icon
/// is a template image and cannot carry a color.
final class MenuBarUpdateBadge: NSView {
    private static let side: CGFloat = 6

    private var centerX: NSLayoutConstraint?
    private(set) var color = NSColor.systemBlue

    /// Call again after the image changes: the styles differ in width.
    static func update(on button: NSButton, version: String?, sharedApp: String? = nil) {
        button.toolTip = sharedApp.map { String(localized: "Sharing audio from \($0)") }
            ?? version.map { String(localized: "Update to \($0) available") }
        let shown = button.subviews.lazy.compactMap { $0 as? MenuBarUpdateBadge }.first
        guard version != nil || sharedApp != nil else {
            shown?.removeFromSuperview()
            return
        }
        let badge = shown ?? add(to: button)
        badge.color = sharedApp == nil ? .systemBlue : .systemRed
        badge.needsDisplay = true
        let width = button.image?.size.width ?? MenuBarIconImage.canvasSize.width
        badge.centerX?.constant = width / 2 + 2
    }

    private static func add(to button: NSButton) -> MenuBarUpdateBadge {
        let badge = MenuBarUpdateBadge()
        badge.translatesAutoresizingMaskIntoConstraints = false
        button.addSubview(badge)
        let centerX = badge.centerXAnchor.constraint(equalTo: button.centerXAnchor)
        badge.centerX = centerX
        NSLayoutConstraint.activate([
            badge.widthAnchor.constraint(equalToConstant: side),
            badge.heightAnchor.constraint(equalToConstant: side),
            centerX,
            badge.centerYAnchor.constraint(equalTo: button.centerYAnchor, constant: 3 - MenuBarIconImage.canvasSize.height / 2)
        ])
        return badge
    }

    override func draw(_ dirtyRect: NSRect) {
        color.setFill()
        NSBezierPath(ovalIn: bounds).fill()
    }

    /// Clicks and the tooltip belong to the button.
    override func hitTest(_ point: NSPoint) -> NSView? { nil }
}
