// FineTune/Views/Components/ListeningModeButton.swift
import AppKit
import SwiftUI

extension ListeningMode {
    /// The Sound menu's own glyph for the mode, from macOS's private symbol catalog, or a
    /// public symbol if that catalog ever lacks it, as an image for an AppKit menu.
    /// The symbol is drawn into a plain template image, which a menu draws like any other.
    /// Drawn at `pointSize` in its own proportions, it cannot be stretched.
    @MainActor
    func menuImage(pointSize: CGFloat = NSImage.menuGlyphPointSize) -> NSImage {
        let configuration = NSImage.SymbolConfiguration(pointSize: pointSize, weight: .regular)
        let symbol: NSImage? = {
            if let name = privateSymbolName, let bundle = Self.privateGlyphs,
               let image = NSImage(symbolName: name, bundle: bundle, variableValue: 1)?.withSymbolConfiguration(configuration) {
                return image
            }
            return NSImage(systemSymbolName: self.symbol, accessibilityDescription: title)?.withSymbolConfiguration(configuration)
        }()
        guard let symbol else { return NSImage() }
        return NSImage.menuTemplate(drawing: symbol, description: title)
    }

    /// The glyph as a SwiftUI symbol: it takes the style's colour and rendering mode, which
    /// the same glyph as an NSImage does not (it drew at about half the brightness).
    var glyph: Image {
        if let name = privateSymbolName, Self.hasPrivateGlyph(name) {
            return Image(_internalSystemName: name)
        }
        return Image(systemName: symbol)
    }

    private static func hasPrivateGlyph(_ name: String) -> Bool {
        guard let bundle = privateGlyphs else { return false }
        return NSImage(symbolName: name, bundle: bundle, variableValue: 1) != nil
    }

    private var privateSymbolName: String? {
        switch self {
        case .off: nil
        case .noiseCancellation: "person.closed.fill"
        case .transparency: "person.open.fill"
        case .adaptive: "person.and.sparkles.fill"
        }
    }

    private static let privateGlyphs = Bundle(path: "/System/Library/CoreServices/CoreGlyphsPrivate.bundle")
}

extension NSImage {
    // Measured on the Sound menu's Listening Mode section (macOS 27.2, 2x screenshot): its
    // glyphs are 14.5 to 15.5 pt tall, drawn at 47% of the text's strength, left-aligned in
    // one column so every title starts at the same place.

    /// The mode glyphs' size in the menu: at 14 pt they measure as the Sound menu's do.
    static let menuGlyphPointSize: CGFloat = 14
    /// The glyph column's width: the widest image (the wand), so every title starts at
    /// the same place, within 0.5 pt of the Sound menu's.
    static let menuGlyphColumnWidth: CGFloat = 18
    /// The glyphs' strength against the text's.
    static let menuGlyphOpacity: CGFloat = 0.47

    /// A symbol drawn into a plain template image, left-aligned in the glyph column and at
    /// the Sound menu's strength. A menu shows such an image at its own size (a symbol image
    /// itself it shrinks to about 10 pt) and lines its title up after the column.
    static func menuTemplate(drawing symbol: NSImage, description: String) -> NSImage {
        let size = NSSize(width: max(menuGlyphColumnWidth, symbol.size.width), height: symbol.size.height)
        let image = NSImage(size: size, flipped: false) { _ in
            symbol.draw(in: NSRect(origin: .zero, size: symbol.size), from: .zero, operation: .sourceOver, fraction: menuGlyphOpacity)
            return true
        }
        image.isTemplate = true
        image.accessibilityDescription = description
        return image
    }

    /// The AutoEQ wand for the listening-mode menu: in one layer, so its sparkles are as
    /// strong as the mode glyphs, and at 14 pt, about their height.
    static func autoEQMenuWand() -> NSImage {
        let configuration = NSImage.SymbolConfiguration(pointSize: 14, weight: .regular).applying(.preferringMonochrome())
        guard let wand = NSImage(systemSymbolName: "wand.and.sparkles", accessibilityDescription: "AutoEQ")?
            .withSymbolConfiguration(configuration) else { return NSImage() }
        return menuTemplate(drawing: wand, description: "AutoEQ")
    }
}

/// Headphones' noise control as a row offers it: the current mode, the modes to offer, and
/// what choosing one does.
struct ListeningModeControl {
    let mode: ListeningMode
    let modes: [ListeningMode]
    let onSelect: (ListeningMode) -> Void
}

/// The current mode's glyph at the AutoEQ wand's size, in the place the wand takes.
struct ListeningModeGlyph: View {
    let mode: ListeningMode
    let color: Color

    /// The wand's width in the row (its symbol at 16 pt is 20 pt wide), so the mode glyph
    /// sits where the wand sits in the other rows.
    static let width: CGFloat = 20

    var body: some View {
        // The mode glyphs are drawn taller than the wand at the same size: at 13.5 pt they
        // match its height (measured in a render). Monochrome: drawn in layers, the glyph
        // was dimmer than the wand.
        mode.glyph
            .font(.system(size: 13.5))
            .symbolRenderingMode(.monochrome)
            .foregroundStyle(color)
            .frame(width: Self.width)
            .frame(minHeight: DesignTokens.Dimensions.minTouchTarget)
            .contentShape(Rectangle())
    }
}

/// The listening-mode button of a headphones row that has no AutoEQ, which has the mode
/// button take the wand's place instead (`AutoEQPicker.listeningMode`).
struct ListeningModeButton: View {
    let control: ListeningModeControl

    @State private var isHovered = false

    var body: some View {
        Button {
            ListeningModeMenu.show(control)
        } label: {
            ListeningModeGlyph(
                mode: control.mode,
                color: isHovered ? DesignTokens.Colors.interactiveHover : DesignTokens.Colors.interactiveDefault
            )
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
        .animation(DesignTokens.Animation.hover, value: isHovered)
        .listeningModeHelp(control.mode)
    }
}

extension View {
    func listeningModeHelp(_ mode: ListeningMode) -> some View {
        help("Listening mode: \(mode.title)")
            .accessibilityLabel("Listening mode")
            .accessibilityValue(mode.title)
    }
}

/// The row's menu, laid out like the Sound menu's headphones section: a Listening Mode
/// header, each mode with its glyph and the current one ticked. Rows with AutoEQ add it
/// last, as the wand it replaces.
@MainActor
enum ListeningModeMenu {
    /// The AutoEQ entry: the profile in use, if any, and what opens the AutoEQ panel.
    struct AutoEQEntry {
        let profileName: String?
        let isEnabled: Bool
        let open: () -> Void
    }

    static let autoEQTitle = "AutoEQ…"

    private final class Target: NSObject {
        let onSelect: (ListeningMode) -> Void
        let onAutoEQ: (() -> Void)?
        init(onSelect: @escaping (ListeningMode) -> Void, onAutoEQ: (() -> Void)?) {
            self.onSelect = onSelect
            self.onAutoEQ = onAutoEQ
        }
        @objc func pick(_ item: NSMenuItem) {
            if let mode = item.representedObject as? ListeningMode { onSelect(mode) }
        }
        @objc func openAutoEQ(_ item: NSMenuItem) { onAutoEQ?() }
    }

    /// The AutoEQ entry's second line: the profile, or nothing when none is chosen.
    static func autoEQSubtitle(profileName: String?, isEnabled: Bool) -> String? {
        guard let profileName else { return nil }
        return isEnabled ? profileName : "\(profileName) (off)"
    }

    /// macOS 27 hides menu item images unless an item asks for its own; the Sound menu
    /// shows these, so this menu does too. `preferredImageVisibility` is set by name: it
    /// came with the macOS 27 SDK, and builds with the macOS 26 SDK (CI's Xcode 26) do not
    /// know it. 1 is `.visible`. Older macOS lacks the property and shows the images anyway.
    static func showImage(of item: NSMenuItem) {
        guard item.responds(to: NSSelectorFromString("setPreferredImageVisibility:")) else { return }
        item.setValue(1, forKey: "preferredImageVisibility")
    }

    static func show(_ control: ListeningModeControl, autoEQ: AutoEQEntry? = nil) {
        let target = Target(onSelect: control.onSelect, onAutoEQ: autoEQ?.open)
        let menu = NSMenu(title: "Listening Mode")
        menu.autoenablesItems = false
        menu.addItem(.sectionHeader(title: "Listening Mode"))
        var current: NSMenuItem?
        for option in control.modes {
            let item = NSMenuItem(title: option.title, action: #selector(Target.pick(_:)), keyEquivalent: "")
            item.target = target
            item.representedObject = option
            item.image = option.menuImage()
            showImage(of: item)
            item.state = option == control.mode ? .on : .off
            if option == control.mode { current = item }
            menu.addItem(item)
        }
        if let autoEQ {
            menu.addItem(.separator())
            let item = NSMenuItem(title: autoEQTitle, action: #selector(Target.openAutoEQ(_:)), keyEquivalent: "")
            item.target = target
            item.image = NSImage.autoEQMenuWand()
            showImage(of: item)
            item.subtitle = autoEQSubtitle(profileName: autoEQ.profileName, isEnabled: autoEQ.isEnabled)
            menu.addItem(item)
        }
        // popUp runs the menu until it closes, so the target lives long enough.
        withExtendedLifetime(target) {
            _ = menu.popUp(positioning: current, at: NSEvent.mouseLocation, in: nil)
        }
    }
}
