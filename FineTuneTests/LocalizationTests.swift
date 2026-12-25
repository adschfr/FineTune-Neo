import Foundation
import Testing
@testable import FineTune

@Suite("German localization")
@MainActor
struct LocalizationTests {
    @Test("Every catalog entry has a German translation", arguments: ["Localizable", "InfoPlist"])
    func catalogIsComplete(name: String) throws {
        for (key, entry) in try Self.entries(name) where entry["shouldTranslate"] as? Bool != false {
            let german = (entry["localizations"] as? [String: Any])?["de"]
            let units = Self.units(in: german)
            #expect(!units.isEmpty, "\(name): \(key) has no German translation")
            for unit in units {
                #expect(unit["state"] == "translated" && unit["value"]?.isEmpty == false, "\(name): \(key) is not translated")
            }
        }
    }

    @Test("Translations keep the placeholders of the source text")
    func placeholdersMatch() throws {
        for (key, entry) in try Self.entries("Localizable") {
            let german = (entry["localizations"] as? [String: Any])?["de"] as? [String: Any]
            // Texts with plural forms are covered by `plurals`.
            guard let value = (german?["stringUnit"] as? [String: String])?["value"], german?["substitutions"] == nil else { continue }
            #expect(Self.placeholders(in: value) == Self.placeholders(in: key), "\(key) → \(value)")
        }
    }

    @Test("Names looked up at run time are in the catalog")
    func iconNamesAreListed() throws {
        let entries = try Self.entries("Localizable")
        for entry in DeviceIconCatalog.allEntries {
            let name = try #require(entry.keywords.first).capitalized
            #expect(entries[name] != nil, "\(name) is missing")
        }
    }

    @Test("The app contains German texts with plural forms")
    func plurals() throws {
        let path = try #require(Bundle.main.path(forResource: "de", ofType: "lproj"))
        let german = try #require(Bundle(path: path))
        let locale = Locale(identifier: "de_DE")
        func text(_ count: Int) -> String {
            String(localized: "\"\("TV")\" disconnected. \(count) apps switched to \("Mac")", bundle: german, locale: locale)
        }
        #expect(text(1) == "„TV“ wurde getrennt. 1 App nutzt jetzt Mac.")
        #expect(text(2) == "„TV“ wurde getrennt. 2 Apps nutzen jetzt Mac.")
        #expect(String(localized: "\(1) devices", bundle: german, locale: locale) == "1 Gerät")
        #expect(String(localized: "\(3) devices", bundle: german, locale: locale) == "3 Geräte")
    }

    private static func entries(_ name: String) throws -> [String: [String: Any]] {
        let url = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent("FineTune/\(name).xcstrings")
        let catalog = try JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any]
        return try #require(catalog?["strings"] as? [String: [String: Any]])
    }

    /// All `stringUnit` values below `node`, plural forms included.
    private static func units(in node: Any?) -> [[String: String]] {
        guard let node = node as? [String: Any] else { return [] }
        return node.flatMap { key, value in
            key == "stringUnit" ? [value as? [String: String] ?? [:]] : units(in: value)
        }
    }

    private static func placeholders(in text: String) -> [String] {
        text.matches(of: /%(?:\d+\$)?(@|lld|%)/).map { String($0.output.1) }.sorted()
    }
}
