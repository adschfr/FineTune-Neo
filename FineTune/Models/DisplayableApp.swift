// FineTune/Models/DisplayableApp.swift
import AppKit
import UniformTypeIdentifiers

/// Represents an app that can be displayed in the UI, either active (currently playing audio)
/// or pinned but inactive (not currently running or producing audio).
enum DisplayableApp: Identifiable {
    case active(AudioApp)
    case pinnedInactive(PinnedAppInfo)

    var id: String {
        switch self {
        case .active(let app):
            // Two instances of one app share the persistence identifier.
            return "\(app.persistenceIdentifier)#\(app.id)"
        case .pinnedInactive(let info):
            return info.persistenceIdentifier
        }
    }

    /// An inactive pin has no PID. Only transfer focus to an unambiguous instance.
    static func startedRow(for identifier: String, in rows: [DisplayableApp]) -> String? {
        var match: String?
        for row in rows {
            guard case .active(let app) = row, app.persistenceIdentifier == identifier else { continue }
            guard match == nil else { return nil }
            match = row.id
        }
        return match
    }

    /// Resolve before drawing the replacement row. Waiting for onChange shows
    /// the closed EQ button for the first frame of playback.
    func eqRow(in rows: [DisplayableApp]) -> DisplayableApp? {
        if let same = rows.first(where: { $0.id == id }) { return same }
        switch self {
        case .active(let app):
            return rows.first { $0.isPinnedInactive && $0.id == app.persistenceIdentifier }
        case .pinnedInactive:
            guard let started = Self.startedRow(for: id, in: rows) else { return nil }
            return rows.first { $0.id == started }
        }
    }

    static func activeApp(withID id: String, in apps: [AudioApp]) -> AudioApp? {
        apps.first { DisplayableApp.active($0).id == id }
    }

    /// Whether this represents a pinned-but-inactive app.
    /// Note: Active apps may also be pinned - check the pinned list directly for that case.
    var isPinnedInactive: Bool {
        switch self {
        case .active:
            return false
        case .pinnedInactive:
            return true
        }
    }

    var isActive: Bool {
        switch self {
        case .active:
            return true
        case .pinnedInactive:
            return false
        }
    }

    var displayName: String {
        switch self {
        case .active(let app):
            return app.name
        case .pinnedInactive(let info):
            return info.displayName
        }
    }

    var icon: NSImage {
        switch self {
        case .active(let app):
            return app.icon
        case .pinnedInactive(let info):
            return Self.loadIcon(bundleID: info.bundleID)
        }
    }

    /// Loads the app icon from a bundle ID, or returns a generic placeholder.
    static func loadIcon(bundleID: String?) -> NSImage {
        if let bundleID,
           let appURL = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) {
            return NSWorkspace.shared.icon(forFile: appURL.path)
        }
        return NSWorkspace.shared.icon(for: .applicationBundle)
    }
}
