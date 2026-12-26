// FineTune/Audio/Engine/AppAudioSharing.swift
import AppKit
import AudioToolbox

/// What was in use before an app's audio was shared. Saved, so a crash does not leave the
/// virtual device as the microphone.
struct AppAudioShareRecord: Codable, Equatable {
    let appIdentifier: String
    let appName: String
    let deviceUID: String
    let selectionMode: DeviceSelectionMode
    let selectedDeviceUIDs: Set<String>
    /// The outputs the app played on. They only count while it did not follow the default.
    let outputUIDs: Set<String>
    let followedDefault: Bool
    /// The outputs ticked for sharing. Anything else was ticked by the user.
    var sharedUIDs: Set<String>
    let inputUID: String?
    let lockedInputUID: String?
    let preferredInputUID: String?
}

/// Plays an app on a virtual device such as BlackHole as well and makes that device the
/// microphone, so another app can record what the app plays.
@MainActor
final class AppAudioSharing {
    enum Failure: Error, Equatable {
        case noVirtualDevice
        case noDeviceChosen
        /// Multi leaves software volume out, so the output would suddenly be louder.
        case softwareVolume
        case microphoneIsPinned
        case microphoneNotSwitched
        case microphoneNotRestored
    }

    private let engine: AudioEngine
    private let isVirtual: (AudioDevice) -> Bool
    private let isRegularApp: (AudioApp) -> Bool
    private let currentInputUID: () -> String?
    /// Called when sharing ends without the shortcut, with the app's icon and the reason if
    /// something failed.
    var onEnded: ((AppAudioShareRecord, NSImage?, Failure?) -> Void)?
    /// The app as it was when sharing began. A browser's audio process can leave the list
    /// for a while and come back.
    private var startedApp: AudioApp?
    /// Counts starts and stops, so observers of an earlier share do nothing.
    private var session = 0
    private var hasInputArrived = false
    private var inputCheck: Task<Void, Never>?
    private var terminationObserver: NSObjectProtocol?
    private var settings: SettingsManager { engine.settingsManager }

    init(
        engine: AudioEngine,
        isVirtual: @escaping (AudioDevice) -> Bool = { $0.id.isVirtualDevice() },
        isRegularApp: @escaping (AudioApp) -> Bool = {
            NSRunningApplication(processIdentifier: $0.id)?.activationPolicy == .regular
        },
        currentInputUID: @escaping () -> String? = AppAudioSharing.systemInputUID
    ) {
        self.engine = engine
        self.isVirtual = isVirtual
        self.isRegularApp = isRegularApp
        self.currentInputUID = currentInputUID
    }

    /// Ends sharing when the app quits.
    func observe() {
        guard terminationObserver == nil else { return }
        terminationObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didTerminateApplicationNotification, object: nil, queue: .main
        ) { [weak self] notification in
            let app = notification.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
            guard let pid = app?.processIdentifier else { return }
            MainActor.assumeIsolated { self?.appQuit(pid: pid) }
        }
    }

    /// Follows the outputs, the app's own choice of outputs and the microphone.
    private func track(_ session: Int) {
        guard session == self.session, let record = settings.appSettings.appAudioShare else { return }
        withObservationTracking {
            _ = engine.deviceVolumeMonitor.defaultDeviceUID
            _ = engine.deviceVolumeMonitor.defaultInputDeviceUID
            _ = Self.isStillShared(record, in: settings)
            _ = usesSoftwareVolume(engine.outputDevices.map(\.uid), besides: record.deviceUID)
        } onChange: { [weak self] in
            Task { @MainActor in
                guard let self, session == self.session else { return }
                self.outputsChanged()
                self.checkInput()
                self.track(session)
            }
        }
    }

    /// Virtual devices that pass their output on as an input.
    var devices: [AudioDevice] {
        let inputUIDs = Set(engine.inputDevices.map(\.uid))
        return engine.outputDevices.filter { inputUIDs.contains($0.uid) && isVirtual($0) }
    }

    /// The chosen device, otherwise BlackHole. Any other device is only used when chosen:
    /// call apps install virtual devices of their own, such as "Microsoft Teams Audio".
    var device: AudioDevice? {
        let devices = devices
        return devices.first { $0.uid == settings.appSettings.appAudioShareDeviceUID }
            ?? devices.first { $0.uid.hasPrefix("BlackHole") }
    }

    /// Why sharing cannot start, whichever app is meant.
    var obstacle: Failure? {
        guard let device, let input = engine.inputDevices.first(where: { $0.uid == device.uid }) else {
            return devices.isEmpty ? .noVirtualDevice : .noDeviceChosen
        }
        return engine.isInputAllowedByBluetoothGuard(input) ? nil : .microphoneIsPinned
    }

    var isActive: Bool { settings.appSettings.appAudioShare != nil }

    /// nil when nothing is shared or the app has quit.
    var sharedApp: AudioApp? {
        engine.processMonitor.activeApps.first { $0.persistenceIdentifier == settings.appSettings.appAudioShare?.appIdentifier }
    }

    /// Apps whose audio can be shared: audible ones first, then the one shared last. Paused
    /// ones count too: playback often starts only once the recording runs. An app that records
    /// is where the audio goes.
    var candidates: [AudioApp] {
        let playing = Set(engine.apps.map(\.id))
        let apps = engine.processMonitor.activeApps.filter {
            !$0.isRunningInput && !engine.isIgnored(identifier: $0.persistenceIdentifier)
                && (playing.contains($0.id) || isRegularApp($0))
        }
        let audible = apps.filter(isAudible)
        let silent = apps.filter { !audible.contains($0) }
        let lastShared = silent.filter { $0.persistenceIdentifier == settings.appSettings.appAudioShareLastApp }
        return audible + lastShared + silent.filter { !lastShared.contains($0) }
    }

    /// The app to share without asking: the only one that can be heard.
    var onlyAudibleApp: AudioApp? {
        let apps = candidates.filter(isAudible)
        guard apps.count == 1, let app = apps.first, isRegularApp(app) else { return nil }
        return app
    }

    /// Goes by the level. Some apps, such as WhatsApp, keep an output running in silence.
    /// The level is measured before the app's volume and mute.
    private func isAudible(_ app: AudioApp) -> Bool {
        engine.apps.contains(app) && engine.getAudioLevel(for: app) > DeviceSwitchMode.audibleLevel
            && !engine.isMuted(for: app) && engine.currentVolume(for: app) > 0
    }

    func start(_ app: AudioApp) throws(Failure) -> AudioDevice {
        guard stop() else { throw .microphoneNotRestored }
        if let obstacle { throw obstacle }
        guard let device, let input = engine.inputDevices.first(where: { $0.uid == device.uid }) else {
            throw .noVirtualDevice
        }

        let identifier = app.persistenceIdentifier
        let mode = settings.getDeviceSelectionMode(for: identifier) ?? .single
        let ticked = settings.getSelectedDeviceUIDs(for: identifier) ?? []
        // An app that has not played yet has only its saved outputs.
        let savedUID = settings.getDeviceRouting(for: identifier).flatMap { isConnected($0) ? $0 : nil }
        let outputs: Set<String>
        var followsDefault = false
        if mode == .multi, ticked.contains(where: isConnected) {
            outputs = ticked
        } else if mode == .single, !engine.isFollowingDefault(for: app), let uid = engine.getDeviceUID(for: app) ?? savedUID {
            outputs = [uid]
        } else {
            outputs = Set([engine.deviceVolumeMonitor.defaultDeviceUID].compactMap { $0 })
            followsDefault = true
        }
        guard !usesSoftwareVolume(outputs, besides: device.uid) else { throw .softwareVolume }

        let shared = outputs.union([device.uid])
        let record = AppAudioShareRecord(
            appIdentifier: identifier,
            appName: app.name,
            deviceUID: device.uid,
            selectionMode: mode,
            selectedDeviceUIDs: ticked,
            outputUIDs: outputs,
            followedDefault: followsDefault,
            sharedUIDs: shared,
            inputUID: inputUID,
            lockedInputUID: settings.lockedInputDeviceUID,
            preferredInputUID: settings.preferredInputDeviceUID
        )
        settings.appSettings.appAudioShare = record
        settings.appSettings.appAudioShareLastApp = identifier
        // On disk before the microphone changes, or a crash right after leaves it switched.
        settings.flushSync()
        guard engine.setLockedInputDevice(input) else {
            settings.appSettings.appAudioShare = nil
            Self.forgetInput(record, in: settings)
            throw .microphoneNotSwitched
        }
        startedApp = app
        engine.setSelectedDeviceUIDs(for: app, to: shared)
        engine.setDeviceSelectionMode(for: app, to: .multi)

        session += 1
        hasInputArrived = false
        track(session)
        checkInputLater()
        return device
    }

    /// Goes back to what was in use before. Outputs or a microphone changed by hand in the
    /// meantime stay as they are. False when the microphone could not be switched back:
    /// sharing stays on then, so it can be tried again.
    @discardableResult
    func stop(quitPID: pid_t? = nil) -> Bool {
        guard let record = settings.appSettings.appAudioShare else { return true }
        session += 1
        // Until macOS reports the virtual device it can still arrive, so it counts as in use.
        let input = startedApp != nil && !hasInputArrived ? record.deviceUID : inputUID
        settings.appSettings.appAudioShare = nil

        if let outputs = Self.outputsAfterSharing(record, in: settings) {
            let apps = sharedApps(record).filter { $0.id != quitPID }
            for app in apps {
                // Mode first: the ticked outputs of an app in Single move nothing.
                engine.setDeviceSelectionMode(for: app, to: outputs.mode)
                engine.setSelectedDeviceUIDs(for: app, to: outputs.uids)
            }
            if apps.isEmpty { Self.save(outputs, for: record, in: settings) }
            if apps.contains(where: \.isRunningInput) { engine.reconcileCallPassthrough() }
        }
        startedApp = nil

        // Whatever happens to the microphone, the virtual device is not kept as the saved one.
        defer { if !isActive { Self.forgetInput(record, in: settings) } }
        guard input == record.deviceUID else { return true }
        let inputs = engine.prioritySortedInputDevices
        if let input = inputs.first(where: { $0.uid == record.inputUID })
            ?? inputs.first(where: { $0.uid != record.deviceUID }) {
            guard engine.setLockedInputDevice(input) else {
                settings.setLockedInputDeviceUID(record.deviceUID)
                settings.appSettings.appAudioShare = record
                return false
            }
            // With the lock on, the saved one may be from before the lock was turned on.
            if input.uid == record.inputUID, !settings.appSettings.lockInputDevice {
                settings.setLockedInputDeviceUID(record.lockedInputUID)
            }
            // Also after a fallback, so Neo goes back when the microphone returns.
            settings.setPreferredInputDeviceUID(record.preferredInputUID)
        }
        return true
    }

    private func end(_ failure: Failure? = nil, quitPID: pid_t? = nil) {
        guard let record = settings.appSettings.appAudioShare else { return }
        let icon = (startedApp ?? sharedApp)?.icon
        let isRestored = stop(quitPID: quitPID)
        onEnded?(record, icon, isRestored ? failure : .microphoneNotRestored)
    }

    /// Ends sharing when macOS did not take the virtual device as the microphone, or when
    /// something else has changed it since. A recording would pick up the room otherwise.
    func checkInput(isDue: Bool = false) {
        guard let record = settings.appSettings.appAudioShare else { return }
        if currentInputUID() == record.deviceUID {
            hasInputArrived = true
        } else if !hasInputArrived {
            if isDue { end(.microphoneNotSwitched) }
        } else if inputUID != record.deviceUID {
            end()
        } else if isDue {
            end(.microphoneNotSwitched)
        } else {
            // The lock switches back to the virtual device, which can fail.
            checkInputLater()
        }
    }

    private func checkInputLater() {
        inputCheck?.cancel()
        inputCheck = Task { [weak self, session] in
            try? await Task.sleep(for: .seconds(1))
            guard !Task.isCancelled, let self, session == self.session else { return }
            self.checkInput(isDue: true)
        }
    }

    /// Keeps the app audible: it follows the default output if it did before, or if none of
    /// its outputs is left. Ends sharing when the app is no longer on the virtual device.
    func outputsChanged() {
        guard var record = settings.appSettings.appAudioShare else { return }
        guard isConnected(record.deviceUID), Self.isStillShared(record, in: settings) else { return end() }
        let ticked = settings.getSelectedDeviceUIDs(for: record.appIdentifier) ?? []
        guard !usesSoftwareVolume(ticked, besides: record.deviceUID) else { return end() }
        guard ticked == record.sharedUIDs else { return }

        var outputs = record.outputUIDs
        if record.followedDefault || !outputs.contains(where: isConnected) {
            outputs = Set([engine.deviceVolumeMonitor.defaultDeviceUID].compactMap { $0 }.filter(isConnected))
        }
        guard !outputs.isEmpty else { return }
        guard !usesSoftwareVolume(outputs, besides: record.deviceUID) else { return end() }
        let shared = outputs.union([record.deviceUID])
        guard shared != record.sharedUIDs else { return }

        record.sharedUIDs = shared
        settings.appSettings.appAudioShare = record
        let apps = sharedApps(record)
        for app in apps { engine.setSelectedDeviceUIDs(for: app, to: shared) }
        if apps.isEmpty { settings.setSelectedDeviceUIDs(for: record.appIdentifier, to: shared) }
    }

    /// Without the app the virtual device would stay the microphone and record silence.
    func appQuit(pid: pid_t) {
        guard startedApp?.id == pid else { return }
        end(quitPID: pid)
    }

    /// After a crash, before the engine reads the settings.
    static func restoreAfterCrash(
        in settings: SettingsManager,
        currentInputUID: () -> String? = systemInputUID,
        setInput: (String) -> Void = setSystemInput
    ) {
        guard let record = settings.appSettings.appAudioShare else { return }
        settings.appSettings.appAudioShare = nil
        if let outputs = outputsAfterSharing(record, in: settings) { save(outputs, for: record, in: settings) }
        forgetInput(record, in: settings)
        // Without "Lock Input Device" the engine leaves the microphone alone.
        if let uid = record.inputUID, uid != record.deviceUID, currentInputUID() == record.deviceUID { setInput(uid) }
    }

    // MARK: - Helpers

    private func isConnected(_ uid: String) -> Bool { engine.outputDevices.contains { $0.uid == uid } }

    /// The chosen app, and another instance of it only if it took over the virtual device
    /// from the saved outputs. macOS leaves the app out of its list once the video has ended,
    /// and for a moment when its output disconnects.
    private func sharedApps(_ record: AppAudioShareRecord) -> [AudioApp] {
        var apps = engine.processMonitor.activeApps.filter {
            $0.persistenceIdentifier == record.appIdentifier
                && ($0 == startedApp || engine.getSelectedDeviceUIDs(for: $0).contains(record.deviceUID))
        }
        if let app = startedApp, !apps.contains(app), engine.heldMultiOutputs(for: app.id) != nil { apps.append(app) }
        return apps
    }

    /// Multi leaves software volume out. Only an output on its own was playing with it, and a
    /// ticked one that is disconnected does not play.
    private func usesSoftwareVolume(_ outputs: some Sequence<String>, besides deviceUID: String) -> Bool {
        let outputs = Set(outputs).subtracting([deviceUID])
        let playing = engine.outputDevices.filter { outputs.contains($0.uid) }
        let software = playing.filter { engine.outputVolumeBackend(for: $0.id) == .software }
        return playing.count == 1 && software.count == 1
    }

    /// The microphone in use. The lock is up to date at once, macOS reports a change later.
    private var inputUID: String? {
        if settings.appSettings.lockInputDevice, let locked = settings.lockedInputDeviceUID,
           engine.inputDevices.contains(where: { $0.uid == locked }) {
            return locked
        }
        return currentInputUID()
    }

    private static func isStillShared(_ record: AppAudioShareRecord, in settings: SettingsManager) -> Bool {
        settings.getDeviceSelectionMode(for: record.appIdentifier) == .multi
            && settings.getSelectedDeviceUIDs(for: record.appIdentifier)?.contains(record.deviceUID) == true
    }

    /// nil when the user has already taken the app off the virtual device.
    private static func outputsAfterSharing(
        _ record: AppAudioShareRecord, in settings: SettingsManager
    ) -> (mode: DeviceSelectionMode, uids: Set<String>)? {
        let ticked = settings.getSelectedDeviceUIDs(for: record.appIdentifier) ?? []
        guard ticked.contains(record.deviceUID) else { return nil }
        // In Single the ticked outputs are only saved, but they come back with Multi.
        let mode = settings.getDeviceSelectionMode(for: record.appIdentifier) ?? .single
        let byUser = record.selectedDeviceUIDs.contains(record.deviceUID) ? ticked : ticked.subtracting([record.deviceUID])
        guard ticked != record.sharedUIDs, !byUser.isEmpty else {
            return (mode == .single ? .single : record.selectionMode, record.selectedDeviceUIDs)
        }
        return (mode, byUser)
    }

    private static func save(
        _ outputs: (mode: DeviceSelectionMode, uids: Set<String>), for record: AppAudioShareRecord, in settings: SettingsManager
    ) {
        settings.setDeviceSelectionMode(for: record.appIdentifier, to: outputs.mode)
        settings.setSelectedDeviceUIDs(for: record.appIdentifier, to: outputs.uids)
    }

    /// Takes the virtual device out of the saved microphones, for example after it was removed.
    private static func forgetInput(_ record: AppAudioShareRecord, in settings: SettingsManager) {
        if settings.lockedInputDeviceUID == record.deviceUID {
            settings.setLockedInputDeviceUID(record.lockedInputUID)
        }
        if settings.preferredInputDeviceUID == record.deviceUID {
            settings.setPreferredInputDeviceUID(record.preferredInputUID)
        }
    }

    nonisolated static func systemInputUID() -> String? {
        try? AudioDeviceID.readDefaultInputDevice().readDeviceUID()
    }

    nonisolated static func setSystemInput(_ uid: String) {
        guard let device = try? AudioDeviceID.readDeviceList().first(where: { (try? $0.readDeviceUID()) == uid }) else { return }
        try? AudioDeviceID.setDefaultInputDevice(device)
    }
}
