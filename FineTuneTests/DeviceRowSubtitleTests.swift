import Testing
@testable import FineTune

@Suite("Device row subtitle")
struct DeviceRowSubtitleTests {
    @Test("No status and no profile: no subtitle")
    func empty() {
        #expect(DeviceRow.subtitle(status: nil, profileName: nil, isEnabled: false) == nil)
    }

    @Test("A status alone, a profile alone, and both")
    func combinations() {
        #expect(DeviceRow.subtitle(status: "On another device", profileName: nil, isEnabled: true) == "On another device")
        #expect(DeviceRow.subtitle(status: nil, profileName: "AirPods Pro 3", isEnabled: false) == "AirPods Pro 3 (off)")
        #expect(DeviceRow.subtitle(status: "On another device", profileName: "AirPods Pro 3", isEnabled: true)
            == "On another device · AirPods Pro 3")
    }
}
