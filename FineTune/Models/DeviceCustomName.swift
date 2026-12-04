// FineTune/Models/DeviceCustomName.swift
import Foundation

nonisolated enum DeviceCustomName {
    static let maxLength = 64

    /// The custom name to store for what the user typed, or nil when the device
    /// should go back to its Core Audio name.
    static func normalized(_ input: String, systemName: String) -> String? {
        let name = cleaned(input)
        if name.isEmpty || name == cleaned(systemName) { return nil }
        return name
    }

    /// One line without control characters, runs of whitespace collapsed, at most `maxLength` long.
    private static func cleaned(_ text: String) -> String {
        // Only the control category: `CharacterSet.controlCharacters` also holds the joiners inside emoji.
        let line = String(String.UnicodeScalarView(text.unicodeScalars.map {
            $0.properties.generalCategory == .control ? " " : $0
        }))
        let words = line.components(separatedBy: .whitespacesAndNewlines).filter { !$0.isEmpty }
        let name = String(words.joined(separator: " ").prefix(maxLength))
            .trimmingCharacters(in: .whitespaces)
        // Joiners and direction marks on their own would show as an empty row.
        let isVisible = name.unicodeScalars.contains {
            !$0.properties.isDefaultIgnorableCodePoint && $0.properties.generalCategory != .format
                && !$0.properties.isWhitespace
        }
        return isVisible ? name : ""
    }
}
