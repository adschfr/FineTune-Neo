// FineTuneTests/AutoEQCatalogUpdateTests.swift
import Testing
@testable import FineTune

@MainActor
@Suite("AutoEQ catalog update check")
struct AutoEQCatalogUpdateTests {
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
