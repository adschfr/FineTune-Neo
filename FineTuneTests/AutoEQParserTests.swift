// FineTuneTests/AutoEQParserTests.swift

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
