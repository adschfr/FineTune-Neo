// FineTuneTests/AutoEQCatalogIDTests.swift
//
// A catalog entry's id names its cached profile file and is what a device's selection
// stores. Two headphones with one id would share both.

import Testing
import Foundation
@testable import FineTune

@Suite("AutoEQ catalog ids")
@MainActor
struct AutoEQCatalogIDTests {

    private func line(_ name: String) -> String {
        let path = name.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? name
        return "- [\(name)](./oratory1990/in-ear/\(path)) by oratory1990 on 711"
    }

    private func catalog(_ names: [String]) -> [AutoEQCatalogEntry] {
        AutoEQFetcher.parseIndexMarkdown(names.map(line).joined(separator: "\n"))
    }

    @Test("Names that differ only in punctuation get different ids",
          arguments: [["CCA CRA", "CCA CRA+"], ["Monster Turbine Pro", "Monster Turbine-Pro"],
                      ["Fostex TH-X00 (mahogany)", "Fostex TH-X00 Mahogany"]])
    func similarNamesGetDifferentIDs(names: [String]) {
        let entries = catalog(names)
        #expect(entries.count == 2)
        #expect(Set(entries.map(\.id)).count == 2)
    }

    @Test("Such an id does not depend on the rest of the catalog")
    func idIsStable() {
        let alone = catalog(["CCA CRA", "CCA CRA+"])
        let withOthers = catalog(["CCA CRA", "CCA CRA+", "CCA CRA 2", "AKG K240 Studio"])
        for entry in alone {
            #expect(withOthers.first { $0.name == entry.name }?.id == entry.id)
        }
    }

    @Test("Every other entry keeps the plain id that stored selections use")
    func otherIDsStayAsTheyWere() {
        let entries = catalog(["AKG K240 Studio", "CCA CRA", "CCA CRA+"])
        #expect(entries.first { $0.name == "AKG K240 Studio" }?.id == "akg-k240-studio")
    }
}
