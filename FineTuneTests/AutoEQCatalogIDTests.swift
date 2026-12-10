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

    private func catalog(_ names: [String], keeping known: [AutoEQCatalogEntry] = []) -> [AutoEQCatalogEntry] {
        AutoEQFetcher.parseIndexMarkdown(names.map(line).joined(separator: "\n"), keeping: known)
    }

    private func id(of name: String, in entries: [AutoEQCatalogEntry]) -> String? {
        entries.first { $0.name == name }?.id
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

    @Test("An id in use stays when a name with the same slug enters the catalog")
    func idSurvivesNewTwin() {
        let before = catalog(["Sony WH-1000XM5", "AKG K240 Studio"])
        let after = catalog(["Sony WH-1000XM5", "Sony WH-1000XM5+", "AKG K240 Studio"], keeping: before)
        #expect(id(of: "Sony WH-1000XM5", in: after) == "sony-wh-1000xm5")
        #expect(Set(after.map(\.id)).count == 3)
    }

    @Test("An id in use stays when the other name with its slug leaves the catalog")
    func idSurvivesLostTwin() {
        let before = catalog(["CCA CRA", "CCA CRA+"])
        let after = catalog(["CCA CRA+"], keeping: before)
        #expect(id(of: "CCA CRA+", in: after) == id(of: "CCA CRA+", in: before))
    }

    @Test("A name that joins others with its slug does not get the plain id")
    func laterTwinGetsOwnID() {
        let before = catalog(["CCA CRA", "CCA CRA+"])
        let after = catalog(["CCA CRA", "CCA CRA+", "CCA-CRA"], keeping: before)
        #expect(id(of: "CCA-CRA", in: after) != "cca-cra")
        #expect(Set(after.map(\.id)).count == 3)
        for entry in before { #expect(id(of: entry.name, in: after) == entry.id) }
    }

    @Test("A name that leaves the catalog and comes back gets its id again")
    func idSurvivesReturn() {
        let before = catalog(["CCA CRA", "CCA CRA+"])
        let without = catalog(["CCA CRA+"], keeping: before)
        let back = catalog(["CCA CRA", "CCA CRA+"], keeping: without)
        #expect(id(of: "CCA CRA", in: back) == id(of: "CCA CRA", in: before))
    }

    @Test("A catalog cached with a shared id gives both names an id of their own")
    func sharedIDFromOldCacheIsReplaced() {
        let cached = ["CCA CRA", "CCA CRA+"].map {
            AutoEQCatalogEntry(id: "cca-cra", name: $0, measuredBy: "oratory1990", relativePath: "")
        }
        let loaded = AutoEQFetcher.withUniqueIDs(cached)
        #expect(Set(loaded.map(\.id)).count == 2)
        // A refresh keeps neither the shared id nor, once replaced, changes the new ones.
        #expect(Set(catalog(["CCA CRA", "CCA CRA+"], keeping: cached).map(\.id)) == Set(loaded.map(\.id)))
        #expect(Set(catalog(["CCA CRA", "CCA CRA+"], keeping: loaded).map(\.id)) == Set(loaded.map(\.id)))
    }

    @Test("Every other entry keeps the plain id that stored selections use")
    func otherIDsStayAsTheyWere() {
        let entries = catalog(["AKG K240 Studio", "CCA CRA", "CCA CRA+"])
        #expect(entries.first { $0.name == "AKG K240 Studio" }?.id == "akg-k240-studio")
    }
}
