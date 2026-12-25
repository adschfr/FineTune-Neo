// FineTune/Settings/Types/SettingsUITypes.swift
import Foundation
import AppKit

// MARK: - App-Wide Settings Enums

enum MenuBarIconStyle: String, Codable, CaseIterable, Identifiable {
    case `default` = "Default"
    case neoWaves = "NeoWaves"
    case neoDevice = "NeoDevice"
    case speaker = "Speaker"
    case device = "Device"
    case waveform = "Waveform"
    case equalizer = "Equalizer"

    var id: String { rawValue }

    /// Shown by the Device style until the output device's symbol is known.
    static let defaultDeviceSymbol = "headphones"

    /// SF Symbol for this style in the settings; nil for the styles that draw the Neo glyph.
    var systemSymbolName: String? {
        switch self {
        case .default, .neoWaves, .neoDevice: return nil
        case .speaker: return "speaker.wave.2.fill"
        case .device: return Self.defaultDeviceSymbol
        case .waveform: return "waveform"
        case .equalizer: return "slider.vertical.3"
        }
    }

    /// Default keeps its stored value from before it drew the Neo glyph.
    var accessibilityName: String {
        switch self {
        case .default:  return "Neo"
        case .neoWaves: return "Neo Waves"
        case .neoDevice: return String(localized: "Neo + Device")
        case .speaker: return String(localized: "Speaker")
        case .device: return String(localized: "Device")
        case .waveform: return String(localized: "Waveform")
        case .equalizer: return String(localized: "Equalizer")
        }
    }

    /// The Neo styles keep their own level source: it is None unless chosen, so the
    /// Default style stays still for everyone who had it before it could show levels.
    var usesNeoLevelSource: Bool {
        self == .default || self == .neoWaves
    }

    /// Whether the icon shows the level that media keys change; then they do not flash
    /// the device icon.
    func showsLevel(neoLevelSource: MenuBarLevelSource) -> Bool {
        switch self {
        case .speaker:              return true
        case .default, .neoWaves:   return neoLevelSource != .none
        case .neoDevice, .device, .waveform, .equalizer: return false
        }
    }

    /// Neo + Device shows the device itself; flashing the device alone would narrow the
    /// icon for a moment and move everything to its left.
    var flashesDevice: Bool {
        self != .neoDevice
    }
}

// MARK: - Menu Bar Level Source

/// What the Speaker and Neo icon styles show in the menu bar. None is offered only for the Neo styles.
nonisolated enum MenuBarLevelSource: String, Codable, CaseIterable, Identifiable, CustomStringConvertible {
    case none
    case output
    case outputAndInput
    case input

    var id: String { rawValue }

    var description: String {
        switch self {
        case .none:           return String(localized: "None")
        case .output:         return String(localized: "Output")
        case .outputAndInput: return String(localized: "Output and Input")
        case .input:          return String(localized: "Input")
        }
    }
}

// MARK: - HUD Style

/// Style of the on-screen HUD shown when media keys drive FineTune's volume.
/// `.tahoe` renders a small top-right pill; `.classic` renders a center-bottom panel
/// with 16 segment tiles matching Apple's pre-Tahoe HUD aesthetic.
enum HUDStyle: String, Codable, CaseIterable, Identifiable {
    case tahoe
    case classic

    var id: String { rawValue }
}

// MARK: - Appearance Preference

/// User preference for app appearance. `.system` follows macOS appearance live;
/// `.light` and `.dark` lock the override regardless of system setting.
enum AppearancePreference: String, Codable, CaseIterable, Identifiable, CustomStringConvertible {
    case system
    case light
    case dark

    var id: String { rawValue }

    var description: String {
        switch self {
        case .system: return String(localized: "System")
        case .light: return String(localized: "Light")
        case .dark: return String(localized: "Dark")
        }
    }
}

extension AppearancePreference {
    /// AppKit appearance override. `nil` means "inherit from window or app".
    /// Apply via `nsView.window?.appearance = value` for any `NSWindow`/`NSPanel`
    /// the app hosts (popup, popover, HUD).
    /// `.aqua` available since macOS 10.9; `.darkAqua` since 10.14.
    var nsAppearance: NSAppearance? {
        switch self {
        case .system: return nil
        case .light: return NSAppearance(named: .aqua)
        case .dark: return NSAppearance(named: .darkAqua)
        }
    }
}

// MARK: - Menu Bar Popup Size

enum MenuBarPopupSize: String, Codable, CaseIterable, Identifiable, CustomStringConvertible {
    case compact
    case comfortable
    case spacious

    var id: String { rawValue }

    var description: String {
        switch self {
        case .compact: return String(localized: "Compact")
        case .comfortable: return String(localized: "Comfortable")
        case .spacious: return String(localized: "Spacious")
        }
    }
}

struct PopupDimensions: Equatable {
    let width: CGFloat
    let contentPadding: CGFloat
    /// Ceiling on the scrollable body. Sized to stay within a 13" MacBook Air's
    /// usable height after the menu bar, since FluidMenuBarExtra does not clamp
    /// the popup against `screen.visibleFrame` vertically.
    let maxContentHeight: CGFloat
}

extension MenuBarPopupSize {
    var dimensions: PopupDimensions {
        switch self {
        case .compact:
            return PopupDimensions(
                width: 470,
                contentPadding: 12,
                maxContentHeight: 560
            )
        case .comfortable:
            return PopupDimensions(
                width: 510,
                contentPadding: 16,
                maxContentHeight: 660
            )
        case .spacious:
            return PopupDimensions(
                width: 560,
                contentPadding: 20,
                maxContentHeight: 760
            )
        }
    }
}

// MARK: - Volume Hotkey Step Size

enum VolumeHotkeyStep: String, Codable, CaseIterable, Identifiable, CustomStringConvertible {
    case coarse
    case normal
    case fine
    case extraFine

    var id: String { rawValue }

    var sliderDelta: Double {
        switch self {
        case .coarse:    return 1.0 / 8.0
        case .normal:    return 1.0 / 16.0
        case .fine:      return 1.0 / 32.0
        case .extraFine: return 1.0 / 64.0
        }
    }

    var description: String {
        let percent = sliderDelta.formatted(.percent.precision(.fractionLength(0...2)).rounded(rule: .toNearestOrAwayFromZero))
        switch self {
        case .coarse:    return String(localized: "Coarse (\(percent))")
        case .normal:    return String(localized: "Normal (\(percent))")
        case .fine:      return String(localized: "Fine (\(percent))")
        case .extraFine: return String(localized: "Extra-Fine (\(percent))")
        }
    }
}

/// Where the device switcher opens.
enum DeviceSwitcherPosition: String, Codable, CaseIterable, Identifiable {
    /// Centred on the pointer, moved inside the screen where needed.
    case pointer
    /// In the middle of the screen in use, like the app switcher of macOS.
    case center

    var id: String { rawValue }

    var displayName: LocalizedStringResource {
        switch self {
        case .pointer: "At the Pointer"
        case .center: "In the Center of the Screen"
        }
    }
}
