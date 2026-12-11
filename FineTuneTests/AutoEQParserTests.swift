// FineTuneTests/AutoEQParserTests.swift

import Foundation
import Testing
@testable import FineTune

@Suite("AutoEQ preamp values")
struct AutoEQParserTests {
    @Test("A preamp that is not a number reads as 0 dB")
    func invalidPreampInFile() throws {
        let text = "Preamp: nan dB\nFilter 1: ON PK Fc 100 Hz Gain -2.0 dB Q 1.41"
        let profile = try #require(AutoEQParser.parse(text: text, name: "Test", source: .imported, id: "test"))
        #expect(profile.preampDB == 0)
    }

    @Test("Validation sets a stored preamp that is not a number to 0 dB")
    func invalidPreampInProfile() {
        let profile = AutoEQProfile(id: "test", name: "Test", source: .imported, preampDB: .nan, filters: [])
        #expect(profile.validated().preampDB == 0)
    }
}

@MainActor
@Suite("AutoEQ search after a catalog refresh")
struct AutoEQSearchRefreshTests {
    @Test("Search finds entries of a refreshed catalog")
    func searchSeesRefreshedCatalog() {
        let fetcher = AutoEQFetcher()
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("FineTuneTests-AutoEQ-\(UUID().uuidString)")
        let manager = AutoEQProfileManager(loader: AutoEQProfileLoader(directory: directory), fetcher: fetcher, loadCatalog: false)

        fetcher.catalog = [AutoEQCatalogEntry(id: "acme-one", name: "Acme One", measuredBy: "oratory1990", relativePath: "x")]

        #expect(manager.search(query: "acme").entries.map(\.id) == ["acme-one"])
    }
}
