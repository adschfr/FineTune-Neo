import Testing
@testable import FineTune

struct DisplayAudioMatcherTests {
    @Test("An EDID match takes precedence over a different display name")
    func matchByID() {
        let outputs = [("1234ABCD-1", "TV", TransportType.hdmi), ("ABCD1234-2", "Dock", TransportType.displayPort)]
        let matches = DisplayAudioMatcher.matches(outputs: outputs, displays: [("abcd1234", "TV")])
        #expect(matches == [1: 0])
    }

    @Test("Ambiguous and unrelated displays keep software volume")
    func ambiguous() {
        let outputs = [("1234ABCD-1", "TV", TransportType.hdmi), ("1234ABCD-2", "TV", TransportType.hdmi)]
        #expect(DisplayAudioMatcher.matches(outputs: outputs, displays: [("1234abcd", "TV")]).isEmpty)
        #expect(DisplayAudioMatcher.matches(outputs: outputs, displays: [(nil, "Dock")]).isEmpty)
        #expect(DisplayAudioMatcher.matches(outputs: [outputs[0]], displays: [(nil, "TV"), (nil, "TV")]).isEmpty)
        #expect(DisplayAudioMatcher.matches(outputs: [outputs[0]], displays: [(nil, " tv ")]) == [0: 0])
    }

    @Test("Only a single unmatched display port can use the transport fallback")
    func transportFallback() {
        let hdmi = ("opaque", "Dock", TransportType.hdmi)
        let dp = ("1234abcd-1", "Panel", TransportType.displayPort)
        let usb = ("audio", "Speaker", TransportType.usb)
        let unknown: (String?, String) = (nil, "External Display")
        #expect(DisplayAudioMatcher.matches(outputs: [hdmi, usb], displays: [unknown]) == [0: 0])
        #expect(DisplayAudioMatcher.matches(outputs: [usb], displays: [unknown]).isEmpty)
        #expect(DisplayAudioMatcher.matches(outputs: [hdmi, dp], displays: [unknown]).isEmpty)
        #expect(DisplayAudioMatcher.matches(outputs: [hdmi], displays: [unknown, unknown]).isEmpty)
        #expect(DisplayAudioMatcher.matches(outputs: [hdmi, dp], displays: [("1234abcd", "Panel"), unknown]) == [1: 0, 0: 1])
    }
}
