import AppKit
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

@Suite("Headphone controls")
struct HeadphoneControlsTests {
    @Test("Battery text lists what is known")
    func batteryText() {
        #expect(HeadphoneBattery(left: 80, right: 87, caseLevel: 39).text == "L 80% · R 87% · Case 39%")
        #expect(HeadphoneBattery(left: 80).text == "L 80%")
        #expect(HeadphoneBattery(caseLevel: 39, single: 55).text == "55% · Case 39%")
        #expect(HeadphoneBattery().text == nil)
    }

    @Test("Mode mask: bit n is mode n + 2, in the Sound menu's order")
    func modeMask() {
        #expect(ListeningMode.available(fromMask: 7) == [.transparency, .adaptive, .noiseCancellation])
        #expect(ListeningMode.available(fromMask: 3) == [.transparency, .noiseCancellation])
        #expect(ListeningMode.available(fromMask: nil) == [.transparency, .noiseCancellation])
        #expect(ListeningMode.available(fromMask: 0) == [.transparency, .noiseCancellation])
    }

    @Test("AutoEQ menu entry shows the profile in use")
    @MainActor
    func autoEQEntrySubtitle() {
        #expect(ListeningModeMenu.autoEQSubtitle(profileName: nil, isEnabled: false) == nil)
        #expect(ListeningModeMenu.autoEQSubtitle(profileName: "AirPods Pro", isEnabled: true) == "AirPods Pro")
        #expect(ListeningModeMenu.autoEQSubtitle(profileName: "AirPods Pro", isEnabled: false) == "AirPods Pro (off)")
    }

    @Test("Mode menu images keep the glyph's proportions")
    @MainActor
    func menuImages() {
        for mode in [ListeningMode.transparency, .adaptive, .noiseCancellation] {
            let image = mode.menuImage()
            #expect(image.isTemplate)
            #expect(image.size.width > 8 && image.size.height > 8)
        }
    }

    @Test("Menu items ask macOS 27 to show their images")
    @MainActor
    func menuImageVisibility() {
        let item = NSMenuItem(title: "Transparency", action: nil, keyEquivalent: "")
        ListeningModeMenu.showImage(of: item)
        // Read by name as well: CI builds with the macOS 26 SDK, which lacks the property.
        if item.responds(to: NSSelectorFromString("preferredImageVisibility")) {
            #expect(item.value(forKey: "preferredImageVisibility") as? Int == 1)
        }
    }

    @Test("Bluetooth address from an output UID")
    func address() {
        #expect(HeadphoneControlsMonitor.bluetoothAddress(fromOutputUID: "AA-BB-CC-DD-EE-FF:output") == "aa-bb-cc-dd-ee-ff")
        #expect(HeadphoneControlsMonitor.bluetoothAddress(fromOutputUID: "BuiltInSpeakerDevice") == nil)
    }

    @Test("Subtitle order: status, battery, profile")
    func subtitleOrder() {
        #expect(DeviceRow.subtitle(status: "On another device", battery: "L 80%", profileName: "P", isEnabled: true)
            == "On another device · L 80% · P")
    }
}

@Suite("Headphone battery symbols")
struct HeadphoneBatterySymbolTests {
    @Test("AirPods Pro: left, right, case with the Pro symbols")
    func pro() {
        let parts = HeadphoneBattery(left: 71, right: 98, caseLevel: 36).parts(pro: true)
        #expect(parts.map(\.symbol) == ["airpodpro.left", "airpodpro.right", "airpodspro.chargingcase.wireless.fill"])
        #expect(parts.map(\.percent) == [71, 98, 36])
    }

    @Test("One battery: a headphones symbol")
    func single() {
        #expect(HeadphoneBattery(single: 55).parts(pro: false).map(\.symbol) == ["headphones"])
    }
}
