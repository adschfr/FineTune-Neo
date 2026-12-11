import AppKit
import AudioToolbox
import Testing
@testable import FineTune

@Suite("URL volume percentages")
@MainActor
struct URLHandlerTests {
    @Test("URL volume matches the displayed percentage for active and inactive apps",
          arguments: [0, 10, 20, 30, 50, 100])
    func displayedPercentage(percent: Int) throws {
        let engine = RecordingURLEngine()
        let handler = URLHandler(audioEngine: engine)
        handler.handleURL(try #require(URL(string:
            "finetune://set-volumes?app=com.test.active&volume=\(percent)&app=com.test.inactive&volume=\(percent)"
        )))

        #expect(engine.volumes.count == 2)
        for identifier in ["com.test.active", "com.test.inactive"] {
            let gain = try #require(engine.volumes[identifier])
            #expect(abs(VolumeMapping.gainToSlider(gain) * 100 - Double(percent)) < 0.0001)
        }
    }

    @Test("Invalid percentages are skipped without losing subsequent valid pairs")
    func invalidPercentages() throws {
        let engine = RecordingURLEngine()
        URLHandler(audioEngine: engine).handleURL(try #require(URL(string:
            "finetune://set-volumes?app=negative&volume=-1&app=over&volume=101&app=text&volume=bad&app=com.test.active&volume=50"
        )))
        #expect(engine.volumes.count == 1)
        #expect(engine.volumes["com.test.active"] == 0.25)
    }

    @Test("set-device routes to a connected output")
    func setDeviceToConnectedOutput() throws {
        let engine = RecordingURLEngine()
        URLHandler(audioEngine: engine).handleURL(try #require(URL(string:
            "finetune://set-device?app=com.test.active&device=uid-speakers"
        )))
        #expect(engine.routedUIDs == ["uid-speakers"])
    }

    @Test("set-device ignores an unknown output and an app in Multi")
    func setDeviceRejected() throws {
        let engine = RecordingURLEngine()
        let handler = URLHandler(audioEngine: engine)
        handler.handleURL(try #require(URL(string: "finetune://set-device?app=com.test.active&device=uid-missing")))
        engine.mode = .multi
        handler.handleURL(try #require(URL(string: "finetune://set-device?app=com.test.active&device=uid-speakers")))
        #expect(engine.routedUIDs.isEmpty)
    }
}

@MainActor
private final class RecordingURLEngine: URLHandlerEngine {
    let settingsManager = SettingsManager(directory: FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString))
    let apps = [AudioApp(id: 42424, processObjectIDs: [], name: "Test App", icon: NSImage(), bundleID: "com.test.active")]
    var volumes: [String: Float] = [:]
    let outputDevices = [AudioDevice(id: AudioDeviceID(43), uid: "uid-speakers", name: "Speakers", icon: nil, supportsAutoEQ: false)]
    var mode = DeviceSelectionMode.single
    var routedUIDs: [String?] = []

    func getDeviceSelectionMode(for app: AudioApp) -> DeviceSelectionMode { mode }

    func setVolume(for app: AudioApp, to volume: Float) { volumes[app.persistenceIdentifier] = volume }
    func getVolume(for app: AudioApp) -> Float { volumes[app.persistenceIdentifier] ?? 1 }
    func setVolumeForInactive(identifier: String, to volume: Float) { volumes[identifier] = volume }
    func setMute(for app: AudioApp, to muted: Bool) { Issue.record("Unexpected mute write") }
    func getMute(for app: AudioApp) -> Bool { false }
    func setDevice(for app: AudioApp, deviceUID: String?) { routedUIDs.append(deviceUID) }
    func setMuteForInactive(identifier: String, to muted: Bool) { Issue.record("Unexpected mute write") }
    func getMuteForInactive(identifier: String) -> Bool { false }
}
