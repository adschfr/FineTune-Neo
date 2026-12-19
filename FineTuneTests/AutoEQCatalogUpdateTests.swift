// FineTuneTests/AutoEQCatalogUpdateTests.swift
import Foundation
import Testing
@testable import FineTune

@MainActor
@Suite("AutoEQ catalog update check")
struct AutoEQCatalogUpdateTests {
    private final class Fetcher: AutoEQFetching {
        var catalog: [AutoEQCatalogEntry] = []
        var catalogState: AutoEQFetcher.FetchState = .idle
        var onCatalogChange: (@MainActor () -> Void)?
        var requests = 0

        func loadCatalog() async {
            await Task.yield()
            catalog = [AutoEQCatalogEntry(id: "test", name: "Test", measuredBy: "", relativePath: "test")]
            onCatalogChange?()
        }

        func fetchProfile(for entry: AutoEQCatalogEntry) async throws -> AutoEQProfile {
            requests += 1
            await Task.yield()
            return AutoEQProfile(id: entry.id, name: entry.name, source: .fetched, preampDB: 0, filters: [])
        }
    }

    @Test("Imported profiles are searchable without a catalog")
    func offlineImports() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: false)
        defer { try? FileManager.default.removeItem(at: directory) }
        try "Preamp: -1 dB\nFilter 1: ON PK Fc 100 Hz Gain -2.0 dB Q 1.41"
            .write(to: directory.appendingPathComponent("Offline.txt"), atomically: true, encoding: .utf8)
        let manager = AutoEQProfileManager(loader: AutoEQProfileLoader(directory: directory), loadCatalog: false)
        #expect(manager.search(query: "offline").entries.map(\.id) == ["Offline"])
    }

    @Test("Startup waits for the catalog and shares an outstanding profile request")
    func startup() async {
        let fetcher = Fetcher()
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let manager = AutoEQProfileManager(loader: AutoEQProfileLoader(directory: directory), fetcher: fetcher)
        async let first = manager.resolveProfile(for: "test")
        async let second = manager.resolveProfile(for: "test")
        let profiles = await [first, second]
        #expect(profiles.compactMap(\.self).map(\.id) == ["test", "test"])
        #expect(fetcher.requests == 1)
    }

    @Test("A downloaded catalog replaces the current one only if it is plausible", arguments: [
        (previous: 0, new: 0, accepted: false),
        (previous: 0, new: 6028, accepted: true),
        (previous: 6028, new: 0, accepted: false),
        (previous: 6028, new: 300, accepted: false),
        (previous: 6028, new: 3013, accepted: false),
        (previous: 6028, new: 3014, accepted: true),
        (previous: 6028, new: 6200, accepted: true),
    ])
    func plausibleUpdate(previous: Int, new: Int, accepted: Bool) {
        #expect(AutoEQFetcher.isValidCatalogUpdate(newCount: new, previousCount: previous) == accepted)
    }
}
