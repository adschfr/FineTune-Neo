// FineTuneTests/AppAudioSharingTests.swift
import AppKit
import AudioToolbox
import Foundation
import Testing
@testable import FineTune

@Suite("Share app audio")
@MainActor
struct AppAudioSharingTests {
    private let speakers = AudioDevice(id: AudioDeviceID(43), uid: "uid-speakers", name: "Speakers", icon: nil, supportsAutoEQ: false)
    private let tv = AudioDevice(id: AudioDeviceID(42), uid: "uid-tv", name: "TV", icon: nil, supportsAutoEQ: false)
    private let virtual = AudioDevice(id: AudioDeviceID(45), uid: "BlackHoleTest_UID", name: "Virtual", icon: nil, supportsAutoEQ: false)
    private let microphone = AudioDevice(id: AudioDeviceID(46), uid: "uid-mic", name: "Microphone", icon: nil, supportsAutoEQ: false)
    private let app = AudioApp(id: 4545, processObjectIDs: [902], name: "Player", icon: NSImage(), bundleID: "com.test.sharing")
    private let paused = AudioApp(id: 4546, processObjectIDs: [901], name: "Paused", icon: NSImage(), bundleID: "com.test.paused")
    private let recorder = AudioApp(id: 4547, processObjectIDs: [903], name: "Recorder", icon: NSImage(), bundleID: "com.test.recorder", isRunningInput: true)
    private let running = RunningObjects()

    private let directory = FileManager.default.temporaryDirectory.appendingPathComponent("FineTuneTests-\(UUID().uuidString)")
    private let settings: SettingsManager
    private let deviceMonitor = MockAudioDeviceMonitor()
    private let deviceVolume: MockDeviceVolumeProviding
    private let processMonitor = StubProcessMonitor()
    private let taps = FakeTapFactory()
    private let engine: AudioEngine
    private let sharing: AppAudioSharing

    init() {
        settings = SettingsManager(directory: directory)
        settings.setDevicePriorityOrder([speakers.uid, tv.uid, virtual.uid])
        settings.setInputDevicePriorityOrder([microphone.uid, virtual.uid])
        settings.setLockedInputDeviceUID(microphone.uid)
        settings.setPreferredInputDeviceUID(microphone.uid)
        for device in [speakers, tv, virtual] { deviceMonitor.addOutputDevice(device) }
        deviceMonitor.inputDevices = [microphone, virtual]

        deviceVolume = MockDeviceVolumeProviding(deviceMonitor: deviceMonitor)
        deviceVolume.volumes = [speakers.id: 0.6, tv.id: 0.2, virtual.id: 1]
        deviceVolume.defaultDeviceID = speakers.id
        deviceVolume.defaultDeviceUID = speakers.uid
        deviceVolume.defaultInputDeviceUID = microphone.uid

        let permission = AudioRecordingPermission()
        permission.status = .authorized
        let taps = self.taps
        let running = self.running
        engine = AudioEngine(
            permission: permission,
            settingsManager: settings,
            autoEQProfileManager: AutoEQProfileManager.isolated(),
            deviceProvider: deviceMonitor,
            processMonitor: processMonitor,
            deviceVolumeMonitor: deviceVolume,
            tapFactory: { app, uids, source in try taps.make(app: app, deviceUIDs: uids, source: source) },
            isAlive: { _ in true },
            isProcessRunning: { running.playing.contains($0) },
            processOutputDeviceUIDs: { _ in ["uid-speakers"] },
            isBluetoothOutput: { _ in false },
            startMonitorsAutomatically: false
        )
        sharing = AppAudioSharing(engine: engine, isVirtual: { $0.uid == "BlackHoleTest_UID" }, isRegularApp: { _ in true }, currentInputUID: { [deviceVolume] in deviceVolume.defaultInputDeviceUID })
    }

    private func play() throws -> FakeTapController {
        processMonitor.activeApps = [app]
        processMonitor.onAppsChanged?([app])
        return try #require(taps.last)
    }

    private func start() async throws {
        _ = try sharing.start(app)
        deviceVolume.defaultInputDeviceUID = settings.lockedInputDeviceUID
        await engine.waitForRoutingPasses()
        await settle()
    }

    private func stop() async {
        sharing.stop()
        await engine.waitForRoutingPasses()
        await settle()
    }

    @Test("The app keeps its output, plays on the virtual device too, and both go back")
    func sharesAndRestores() async throws {
        let tap = try play()
        try await start()
        #expect(sharing.isActive)
        #expect(Set(tap.currentDeviceUIDs) == [speakers.uid, virtual.uid])
        #expect(settings.lockedInputDeviceUID == virtual.uid)

        await stop()
        #expect(!sharing.isActive)
        #expect(tap.currentDeviceUIDs == [speakers.uid])
        #expect(engine.isFollowingDefault(for: app))
        #expect(settings.lockedInputDeviceUID == microphone.uid)
        #expect(settings.preferredInputDeviceUID == microphone.uid)
    }

    @Test("An app in Multi gets its own outputs back")
    func restoresMulti() async throws {
        let tap = try play()
        engine.setSelectedDeviceUIDs(for: app, to: [speakers.uid, tv.uid])
        engine.setDeviceSelectionMode(for: app, to: .multi)
        await engine.waitForRoutingPasses()
        await settle()
        try await start()
        #expect(Set(tap.currentDeviceUIDs) == [speakers.uid, tv.uid, virtual.uid])
        await stop()
        #expect(Set(tap.currentDeviceUIDs) == [speakers.uid, tv.uid])
        #expect(engine.getDeviceSelectionMode(for: app) == .multi)
    }

    @Test("Outputs and microphone changed by hand stay as they are")
    func keepsManualChanges() async throws {
        let tap = try play()
        try await start()
        engine.setSelectedDeviceUIDs(for: app, to: [tv.uid])
        settings.setLockedInputDeviceUID("uid-other")
        deviceVolume.defaultInputDeviceUID = "uid-other"
        await stop()
        #expect(tap.currentDeviceUIDs == [tv.uid])
        #expect(settings.lockedInputDeviceUID == "uid-other")
    }

    @Test("An app that has quit gets its saved outputs back")
    func restoresAfterTheAppQuit() async throws {
        _ = try play()
        try await start()
        processMonitor.activeApps = []
        processMonitor.onAppsChanged?([])
        await stop()
        #expect(settings.getDeviceSelectionMode(for: app.persistenceIdentifier) == .single)
        #expect(settings.getSelectedDeviceUIDs(for: app.persistenceIdentifier) == [])
    }

    @Test("After a crash the next launch goes back to the saved state")
    func restoresAfterCrash() async throws {
        _ = try play()
        try await start()
        var input: String?
        AppAudioSharing.restoreAfterCrash(in: settings, currentInputUID: { virtual.uid }, setInput: { input = $0 })
        #expect(input == microphone.uid)
        #expect(settings.appSettings.appAudioShare == nil)
        #expect(settings.getDeviceSelectionMode(for: app.persistenceIdentifier) == .single)
        #expect(settings.lockedInputDeviceUID == microphone.uid)
    }

    @Test("An output with software volume is refused, nothing changes")
    func refusesSoftwareVolume() async throws {
        let tap = try play()
        deviceVolume.autoDetectedTiersByID[speakers.id] = .software
        #expect(throws: AppAudioSharing.Failure.softwareVolume) { try sharing.start(app) }
        #expect(!sharing.isActive)
        #expect(tap.currentDeviceUIDs == [speakers.uid])
        #expect(settings.lockedInputDeviceUID == microphone.uid)
    }

    @Test("Without a virtual device sharing does not start")
    func needsAVirtualDevice() throws {
        _ = try play()
        deviceMonitor.inputDevices = [microphone]
        #expect(sharing.devices.isEmpty)
        #expect(throws: AppAudioSharing.Failure.noVirtualDevice) { try sharing.start(app) }
    }

    @Test("The virtual device of a call app is only used when chosen")
    func leavesOtherVirtualDevicesAlone() throws {
        let tap = try play()
        deviceMonitor.inputDevices = [microphone, tv]
        let sharing = AppAudioSharing(engine: engine, isVirtual: { $0.uid == "uid-tv" }, isRegularApp: { _ in true }, currentInputUID: { [deviceVolume] in deviceVolume.defaultInputDeviceUID })
        #expect(sharing.device == nil)
        #expect(throws: AppAudioSharing.Failure.noDeviceChosen) { try sharing.start(app) }
        #expect(tap.currentDeviceUIDs == [speakers.uid])
        #expect(settings.lockedInputDeviceUID == microphone.uid)

        settings.appSettings.appAudioShareDeviceUID = tv.uid
        #expect(sharing.device?.uid == tv.uid)
        #expect(sharing.obstacle == nil)
    }

    @Test("Without a virtual device the shortcut says so and asks for no app")
    func shortcutWithoutAVirtualDevice() throws {
        _ = try play()
        deviceMonitor.inputDevices = [microphone]
        running.playing = []
        let hud = RecordingHUDController()
        let registry = makeRegistry(hud) { _ in Issue.record("Asked for an app"); return nil }
        registry.dispatch(.shareAppAudio)
        #expect(hud.messages == ["No virtual audio device found"])
        #expect(!sharing.isActive)
        #expect(settings.lockedInputDeviceUID == microphone.uid)
    }

    @Test("A virtual device removed while sharing is not kept as the microphone")
    func forgetsARemovedDevice() async throws {
        let tap = try play()
        try await start()
        deviceMonitor.inputDevices = [microphone]
        deviceMonitor.removeOutputDevice(uid: virtual.uid)
        deviceVolume.defaultInputDeviceUID = microphone.uid
        settings.setLockedInputDeviceUID(microphone.uid)
        deviceMonitor.onDeviceDisconnected?(virtual.uid, virtual.name)
        await engine.waitForRoutingPasses()
        await settle()
        #expect(tap.currentDeviceUIDs == [speakers.uid])

        await stop()
        #expect(tap.currentDeviceUIDs == [speakers.uid])
        #expect(engine.getDeviceSelectionMode(for: app) == .single)
        #expect(settings.preferredInputDeviceUID == microphone.uid)
    }

    @Test("An output ticked while sharing stays, the virtual device goes")
    func keepsAnAddedOutput() async throws {
        let tap = try play()
        try await start()
        engine.setSelectedDeviceUIDs(for: app, to: [speakers.uid, tv.uid, virtual.uid])
        await stop()
        #expect(Set(tap.currentDeviceUIDs) == [speakers.uid, tv.uid])
    }

    @Test("The app follows a new default output while it is shared")
    func followsTheDefault() async throws {
        let tap = try play()
        try await start()
        deviceVolume.defaultDeviceID = tv.id
        deviceVolume.defaultDeviceUID = tv.uid
        sharing.outputsChanged()
        await engine.waitForRoutingPasses()
        await settle()
        #expect(Set(tap.currentDeviceUIDs) == [tv.uid, virtual.uid])

        await stop()
        #expect(tap.currentDeviceUIDs == [tv.uid])
        #expect(engine.getDeviceSelectionMode(for: app) == .single)
    }

    @Test("When its only output disconnects the shared app stays audible on the default")
    func staysAudible() async throws {
        let tap = try play()
        engine.setDevice(for: app, deviceUID: tv.uid)
        await engine.waitForRoutingPasses()
        await settle()
        try await start()
        #expect(Set(tap.currentDeviceUIDs) == [tv.uid, virtual.uid])

        deviceMonitor.removeOutputDevice(uid: tv.uid)
        deviceMonitor.onDeviceDisconnected?(tv.uid, tv.name)
        sharing.outputsChanged()
        await engine.waitForRoutingPasses()
        await settle()
        #expect(Set(tap.currentDeviceUIDs) == [speakers.uid, virtual.uid])
    }

    @Test("It stays audible when macOS drops the app for a moment along with the output")
    func staysAudibleWhileMissing() async throws {
        let tap = try play()
        engine.setDevice(for: app, deviceUID: tv.uid)
        await engine.waitForRoutingPasses()
        await settle()
        try await start()

        processMonitor.activeApps = []
        processMonitor.onAppsChanged?([])
        deviceMonitor.removeOutputDevice(uid: tv.uid)
        deviceMonitor.onDeviceDisconnected?(tv.uid, tv.name)
        sharing.outputsChanged()
        processMonitor.activeApps = [app]
        processMonitor.onAppsChanged?([app])
        await engine.waitForRoutingPasses()
        await settle()
        #expect(taps.last === tap)
        #expect(Set(tap.currentDeviceUIDs) == [speakers.uid, virtual.uid])
    }

    @Test("Sharing ends when the new default output uses software volume")
    func endsOnSoftwareVolume() async throws {
        let tap = try play()
        try await start()
        deviceVolume.autoDetectedTiersByID[tv.id] = .software
        deviceVolume.defaultDeviceID = tv.id
        deviceVolume.defaultDeviceUID = tv.uid
        sharing.outputsChanged()
        await engine.waitForRoutingPasses()
        await settle()
        #expect(!sharing.isActive)
        #expect(tap.currentDeviceUIDs == [tv.uid])
        #expect(settings.lockedInputDeviceUID == microphone.uid)
    }

    @Test("Sharing ends when the app quits")
    func endsWhenTheAppQuits() async throws {
        _ = try play()
        try await start()
        sharing.appQuit(pid: 1)
        #expect(sharing.isActive)
        sharing.appQuit(pid: app.id)
        #expect(!sharing.isActive)
        #expect(settings.lockedInputDeviceUID == microphone.uid)
        #expect(settings.getDeviceSelectionMode(for: app.persistenceIdentifier) == .single)
    }

    @Test("An app that records too, such as a browser, stays shared")
    func sharesAnAppThatRecords() async throws {
        let tap = try play()
        try await start()
        let recording = AudioApp(id: app.id, processObjectIDs: app.processObjectIDs, name: app.name, icon: app.icon, bundleID: app.bundleID, isRunningInput: true)
        processMonitor.activeApps = [recording]
        processMonitor.onAppsChanged?([recording])
        await engine.waitForRoutingPasses()
        #expect(!tap.isInvalidated)
        #expect(Set(tap.currentDeviceUIDs) == [speakers.uid, virtual.uid])

        await stop()
        #expect(tap.isInvalidated)
        #expect(taps.created.count == 1)
        #expect(settings.getDeviceSelectionMode(for: app.persistenceIdentifier) == .single)
    }

    @Test("Hiding the app ends sharing and leaves it without a tap")
    func endsWhenTheAppIsHidden() async throws {
        let tap = try play()
        try await start()
        engine.ignoreApp(app)
        await settle()
        await engine.waitForRoutingPasses()
        #expect(!sharing.isActive)
        #expect(tap.isInvalidated)
        #expect(taps.created.count == 1)
        #expect(settings.lockedInputDeviceUID == microphone.uid)
    }

    @Test("A lock turned on while sharing keeps the restored microphone")
    func lockTurnedOnWhileSharing() async throws {
        settings.appSettings.lockInputDevice = false
        settings.setLockedInputDeviceUID("uid-old")
        _ = try play()
        try await start()
        settings.appSettings.lockInputDevice = true
        await stop()
        #expect(settings.lockedInputDeviceUID == microphone.uid)
    }

    @Test("Turning it on and off before macOS reports the microphone restores it")
    func quickToggle() throws {
        _ = try play()
        for _ in 0..<2 {
            _ = try sharing.start(app)
            #expect(settings.appSettings.appAudioShare?.inputUID == microphone.uid)
            #expect(settings.lockedInputDeviceUID == virtual.uid)
            sharing.stop()
            #expect(settings.lockedInputDeviceUID == microphone.uid)
        }
        // The report of the first press arrives late.
        deviceVolume.defaultInputDeviceUID = virtual.uid
        _ = try sharing.start(app)
        #expect(settings.appSettings.appAudioShare?.inputUID == microphone.uid)
    }

    @Test("A microphone that was unplugged stays the preferred one")
    func keepsThePreferredMicrophone() async throws {
        let other = AudioDevice(id: AudioDeviceID(47), uid: "uid-other-mic", name: "Other", icon: nil, supportsAutoEQ: false)
        _ = try play()
        try await start()
        deviceMonitor.inputDevices = [virtual, other]
        await stop()
        #expect(settings.lockedInputDeviceUID == other.uid)
        #expect(settings.preferredInputDeviceUID == microphone.uid)
    }

    @Test("Presses while the menu is open are ignored")
    func ignoresPressesWhileChoosing() throws {
        _ = try play()
        processMonitor.activeApps = [app, paused]
        running.playing = []
        var registry: ShortcutsRegistry?
        var asked = 0
        registry = makeRegistry(RecordingHUDController()) { apps in
            asked += 1
            if asked == 1 { registry?.dispatch(.shareAppAudio) }
            return apps.first
        }
        registry?.dispatch(.shareAppAudio)
        #expect(asked == 1)
        #expect(sharing.isActive)
        #expect(settings.appSettings.appAudioShare?.inputUID == microphone.uid)
    }

    @Test("An app that quits while the menu is open is not shared")
    func ignoresAQuitApp() throws {
        _ = try play()
        running.playing = []
        let registry = makeRegistry(RecordingHUDController()) { apps in
            processMonitor.activeApps = []
            return apps.first
        }
        registry.dispatch(.shareAppAudio)
        #expect(!sharing.isActive)
        #expect(settings.lockedInputDeviceUID == microphone.uid)
    }

    @Test("The record survives saving and loading")
    func recordIsSaved() async throws {
        _ = try play()
        try await start()
        let data = try JSONEncoder().encode(settings.appSettings)
        let loaded = try JSONDecoder().decode(AppSettings.self, from: data)
        #expect(loaded.appAudioShare == settings.appSettings.appAudioShare)
        #expect(loaded.appAudioShare != nil)
    }

    @Test("An app that is paused when sharing stops leaves the virtual device")
    func restoresAPausedApp() async throws {
        let tap = try play()
        try await start()
        running.playing = []
        await stop()
        #expect(engine.getDeviceSelectionMode(for: app) == .single)
        #expect(tap.currentDeviceUIDs == [speakers.uid])
    }

    @Test("The only audible app is taken, a recording one is never offered")
    func picksTheOnlyAudibleApp() throws {
        let tap = try play()
        tap.audioLevel = 0.5
        processMonitor.activeApps = [paused, app, recorder]
        #expect(sharing.onlyAudibleApp?.id == app.id)
        #expect(sharing.candidates.map(\.id) == [app.id, paused.id])
    }

    @Test("An app that keeps its output running in silence is not taken without asking")
    func asksForASilentApp() throws {
        let tap = try play()
        tap.audioLevel = 0
        processMonitor.activeApps = [app, paused]
        #expect(sharing.onlyAudibleApp == nil)
        var offered: [pid_t] = []
        let registry = makeRegistry(RecordingHUDController()) { offered = $0.map(\.id); return $0.last }
        registry.dispatch(.shareAppAudio)
        #expect(offered == [app.id, paused.id])
        #expect(settings.appSettings.appAudioShare?.appIdentifier == paused.persistenceIdentifier)

        // The next time the app shared last comes first.
        registry.dispatch(.shareAppAudio)
        #expect(sharing.candidates.map(\.id) == [paused.id, app.id])
    }

    @Test("With no app or several apps audible the user is asked")
    func asksWhenUnclear() throws {
        running.playing = [901, 902]
        processMonitor.activeApps = [app, paused]
        processMonitor.onAppsChanged?([app, paused])
        #expect(taps.created.count == 2)
        for tap in taps.created { tap.audioLevel = 0.5 }
        #expect(sharing.onlyAudibleApp == nil)
        var offered: [[pid_t]] = []
        let hud = RecordingHUDController()
        let registry = makeRegistry(hud) { offered.append($0.map(\.id)); return nil }

        running.playing = []
        registry.dispatch(.shareAppAudio)
        running.playing = [901, 902]
        registry.dispatch(.shareAppAudio)
        #expect(offered.map(Set.init) == [[app.id, paused.id], [app.id, paused.id]])
        #expect(!sharing.isActive)
        #expect(hud.messages.isEmpty)
    }

    @Test("A muted app and one at volume zero are not taken without asking")
    func asksForAMutedApp() throws {
        try play().audioLevel = 0.5
        #expect(sharing.onlyAudibleApp?.id == app.id)
        engine.setMute(for: app, to: true)
        #expect(sharing.onlyAudibleApp == nil)
        engine.setMute(for: app, to: false)
        engine.setVolume(for: app, to: 0)
        #expect(sharing.onlyAudibleApp == nil)
        #expect(sharing.candidates.map(\.id) == [app.id])
    }

    @Test("Another instance of the app is left alone")
    func sharesOneInstance() async throws {
        let other = AudioApp(id: 4548, processObjectIDs: [904], name: "Player", icon: NSImage(), bundleID: app.bundleID)
        running.playing = [902, 904]
        processMonitor.activeApps = [app, other]
        processMonitor.onAppsChanged?([app, other])
        try await start()
        #expect(engine.getDeviceSelectionMode(for: app) == .multi)
        #expect(engine.getDeviceSelectionMode(for: other) == .single)
        sharing.appQuit(pid: other.id)
        #expect(sharing.isActive)
        await stop()
        #expect(engine.getDeviceSelectionMode(for: app) == .single)
        #expect(engine.getSelectedDeviceUIDs(for: app).isEmpty)
    }

    @Test("A ticked output that is disconnected does not hide software volume")
    func refusesSoftwareVolumeInMulti() async throws {
        let tap = try play()
        deviceVolume.autoDetectedTiersByID[tv.id] = .software
        engine.setSelectedDeviceUIDs(for: app, to: [tv.uid, "uid-headphones"])
        engine.setDeviceSelectionMode(for: app, to: .multi)
        await engine.waitForRoutingPasses()
        await settle()
        #expect(throws: AppAudioSharing.Failure.softwareVolume) { try sharing.start(app) }
        #expect(tap.currentDeviceUIDs == [tv.uid])
        #expect(settings.lockedInputDeviceUID == microphone.uid)
    }

    @Test("Sharing ends when only an output with software volume is left")
    func endsWhenSoftwareVolumeIsLeft() async throws {
        let tap = try play()
        deviceVolume.autoDetectedTiersByID[tv.id] = .software
        engine.setSelectedDeviceUIDs(for: app, to: [speakers.uid, tv.uid])
        engine.setDeviceSelectionMode(for: app, to: .multi)
        try await start()
        #expect(sharing.isActive)

        deviceMonitor.removeOutputDevice(uid: speakers.uid)
        deviceMonitor.onDeviceDisconnected?(speakers.uid, speakers.name)
        await settle()
        await engine.waitForRoutingPasses()
        await settle()
        #expect(!sharing.isActive)
        #expect(tap.currentDeviceUIDs == [tv.uid])
        #expect(settings.getSelectedDeviceUIDs(for: app.persistenceIdentifier) == [speakers.uid, tv.uid])
    }

    @Test("Switching the app to Single ends sharing and takes the virtual device out of Multi", arguments: [true, false])
    func singleForgetsTheVirtualDevice(isObserved: Bool) async throws {
        let tap = try play()
        engine.setSelectedDeviceUIDs(for: app, to: [speakers.uid, tv.uid])
        engine.setDeviceSelectionMode(for: app, to: .multi)
        try await start()
        engine.setDeviceSelectionMode(for: app, to: .single)
        if isObserved { await settle() } else { sharing.stop() }
        await engine.waitForRoutingPasses()
        await settle()
        #expect(!sharing.isActive)
        #expect(tap.currentDeviceUIDs == [speakers.uid])
        #expect(settings.getDeviceSelectionMode(for: app.persistenceIdentifier) == .single)
        #expect(settings.getSelectedDeviceUIDs(for: app.persistenceIdentifier) == [speakers.uid, tv.uid])
        #expect(settings.lockedInputDeviceUID == microphone.uid)
    }

    @Test("Removing the virtual device ends sharing and says so")
    func endsWhenTheDeviceIsRemoved() async throws {
        let tap = try play()
        let hud = RecordingHUDController()
        let registry = makeRegistry(hud) { _ in nil }
        try await start()
        deviceMonitor.inputDevices = [microphone]
        deviceMonitor.removeOutputDevice(uid: virtual.uid)
        deviceMonitor.onDeviceDisconnected?(virtual.uid, virtual.name)
        deviceVolume.defaultInputDeviceUID = microphone.uid
        await settle()
        await engine.waitForRoutingPasses()
        await settle()
        #expect(!sharing.isActive)
        #expect(hud.messages == ["No longer shared"])
        #expect(tap.currentDeviceUIDs == [speakers.uid])
        #expect(settings.preferredInputDeviceUID == microphone.uid)
        _ = registry
    }

    @Test("When macOS refuses the microphone nothing is shared")
    func refusedMicrophone() async throws {
        let tap = try play()
        tap.audioLevel = 0.5
        deviceVolume.onSetDefaultInput = { _ in false }
        let hud = RecordingHUDController()
        makeRegistry(hud) { _ in nil }.dispatch(.shareAppAudio)
        await engine.waitForRoutingPasses()
        await settle()
        #expect(hud.messages == ["Microphone could not be switched"])
        #expect(!sharing.isActive)
        #expect(tap.currentDeviceUIDs == [speakers.uid])
        #expect(settings.lockedInputDeviceUID == microphone.uid)
        #expect(settings.preferredInputDeviceUID == microphone.uid)
    }

    @Test("Sharing ends when the microphone never arrives")
    func microphoneDoesNotArrive() throws {
        _ = try play()
        var failure: AppAudioSharing.Failure?
        sharing.onEnded = { failure = $2 }
        _ = try sharing.start(app)
        sharing.checkInput()
        #expect(sharing.isActive)
        sharing.checkInput(isDue: true)
        #expect(!sharing.isActive)
        #expect(failure == .microphoneNotSwitched)
        #expect(settings.lockedInputDeviceUID == microphone.uid)
    }

    @Test("Another microphone chosen while sharing ends it and stays", arguments: [true, false])
    func microphoneChanged(isLocked: Bool) async throws {
        _ = try play()
        settings.appSettings.lockInputDevice = isLocked
        try await start()
        await settle()
        deviceVolume.defaultInputDeviceUID = tv.uid
        await settle()
        // The lock puts the virtual device back.
        #expect(sharing.isActive == isLocked)
        if !isLocked { #expect(settings.lockedInputDeviceUID == microphone.uid) }
    }

    @Test("With the lock on, sharing ends if the virtual device does not come back", arguments: [true, false])
    func lockBringsTheMicrophoneBack(comesBack: Bool) async throws {
        _ = try play()
        try await start()
        let hud = RecordingHUDController()
        let registry = makeRegistry(hud) { _ in nil }
        deviceVolume.defaultInputDeviceUID = "uid-other"
        await settle()
        #expect(sharing.isActive)
        if comesBack { deviceVolume.defaultInputDeviceUID = virtual.uid }
        sharing.checkInput(isDue: true)
        #expect(sharing.isActive == comesBack)
        #expect(hud.messages == (comesBack ? [] : ["Microphone could not be switched"]))
        #expect(hud.messageIcons.allSatisfy { $0 === app.icon })
        #expect(settings.lockedInputDeviceUID == (comesBack ? virtual.uid : microphone.uid))
        _ = registry
    }

    @Test("Without the lock, turning it off early still sets the microphone")
    func quickToggleWithoutLock() throws {
        _ = try play()
        settings.appSettings.lockInputDevice = false
        var inputs: [AudioDeviceID] = []
        deviceVolume.onSetDefaultInput = { inputs.append($0); return true }
        _ = try sharing.start(app)
        #expect(sharing.stop())
        #expect(inputs == [virtual.id, microphone.id])
    }

    @Test("A microphone that cannot be switched back keeps sharing on for another try")
    func retriesTheMicrophone() async throws {
        let tap = try play()
        try await start()
        deviceVolume.onSetDefaultInput = { _ in false }
        let hud = RecordingHUDController()
        let registry = makeRegistry(hud) { _ in nil }
        registry.dispatch(.shareAppAudio)
        #expect(sharing.isActive)
        deviceVolume.onSetDefaultInput = { _ in true }
        registry.dispatch(.shareAppAudio)
        #expect(!sharing.isActive)
        #expect(hud.messages == ["Microphone could not be switched back", "No longer shared"])
        await engine.waitForRoutingPasses()
        await settle()
        #expect(tap.currentDeviceUIDs == [speakers.uid])
        #expect(settings.lockedInputDeviceUID == microphone.uid)
    }

    @Test("The record is on disk before the microphone changes")
    func savesTheRecordFirst() throws {
        _ = try play()
        var saved: AppAudioShareRecord?
        deviceVolume.onSetDefaultInput = { [directory] _ in
            saved = SettingsManager(directory: directory).appSettings.appAudioShare
            return true
        }
        _ = try sharing.start(app)
        #expect(saved != nil)
        #expect(saved?.inputUID == microphone.uid)
    }

    @Test("A paused app can be shared before it plays")
    func sharesAPausedApp() async throws {
        let tap = try play()
        running.playing = []
        let registry = makeRegistry(RecordingHUDController()) { $0.first }
        registry.dispatch(.shareAppAudio)
        deviceVolume.defaultInputDeviceUID = virtual.uid
        await engine.waitForRoutingPasses()
        await settle()
        #expect(Set(tap.currentDeviceUIDs) == [speakers.uid, virtual.uid])
    }

    @Test("The shortcut turns sharing on and off")
    func shortcutToggles() throws {
        try play().audioLevel = 0.5
        let hud = RecordingHUDController()
        let registry = makeRegistry(hud) { _ in nil }
        registry.dispatch(.shareAppAudio)
        #expect(sharing.isActive)
        registry.dispatch(.shareAppAudio)
        #expect(!sharing.isActive)
        #expect(hud.messages == ["Shared through Virtual", "No longer shared"])
    }

    private func makeRegistry(
        _ hud: RecordingHUDController, choose: @escaping @MainActor ([AudioApp]) -> AudioApp?
    ) -> ShortcutsRegistry {
        ShortcutsRegistry(
            settings: settings,
            popupController: RecordingPopupController(),
            resolver: StubTargetResolver(target: nil),
            audioEngine: engine,
            hud: hud,
            audioSharing: sharing,
            chooseAppToShare: choose
        )
    }
}

/// The process objects that play.
@MainActor
private final class RunningObjects {
    var playing: Set<AudioObjectID> = [902]
}
