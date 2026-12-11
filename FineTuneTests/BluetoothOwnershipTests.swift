import Testing
@testable import FineTune

@Suite("Bluetooth output on another device")
struct BluetoothOwnershipTests {
    private let placeholder = AudioDeviceMonitor.placeholderRouteProfile
    private let realRoute: UInt32 = 0x7461_636C  // 'tacl'

    @Test("Owned here is never elsewhere")
    func ownedHere() {
        #expect(!AudioDeviceMonitor.isElsewhere(owned: true, routeProfile: placeholder))
        #expect(!AudioDeviceMonitor.isElsewhere(owned: true, routeProfile: realRoute))
    }

    @Test("Not owned and on the placeholder route is elsewhere")
    func takenOnPlaceholder() {
        #expect(AudioDeviceMonitor.isElsewhere(owned: false, routeProfile: placeholder))
    }

    @Test("Not owned but routed to this Mac is not elsewhere (22:27:43)")
    func staleOwnership() {
        #expect(!AudioDeviceMonitor.isElsewhere(owned: false, routeProfile: realRoute))
    }

    @Test("Routed in advance after being away is still elsewhere (macOS's predictive route)")
    func predictiveRoute() {
        #expect(AudioDeviceMonitor.isElsewhere(owned: false, routeProfile: realRoute, seenElsewhere: true))
        #expect(!AudioDeviceMonitor.isElsewhere(owned: true, routeProfile: realRoute, seenElsewhere: true))
    }

    @Test("Without the route profile the ownership flag decides")
    func noProfile() {
        #expect(AudioDeviceMonitor.isElsewhere(owned: false, routeProfile: nil))
    }
}
