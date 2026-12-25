// FineTune/Audio/Engine/AppAudioSharing.swift
import AppKit

/// What was in use before an app's audio was shared. Saved, so a crash does not leave the
/// virtual device as the microphone.
struct AppAudioShareRecord: Codable, Equatable {
    let appIdentifier: String
    let appName: String
    let deviceUID: String
    let selectionMode: DeviceSelectionMode
    let selectedDeviceUIDs: Set<String>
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
    }

    private let engine: AudioEngine
    private let isVirtual: (AudioDevice) -> Bool
    private let isRegularApp: (AudioApp) -> Bool
    private var settings: SettingsManager { engine.settingsManager }

    init(
        engine: AudioEngine,
        isVirtual: @escaping (AudioDevice) -> Bool = { $0.id.isVirtualDevice() },
        isRegularApp: @escaping (AudioApp) -> Bool = {
            NSRunningApplication(processIdentifier: $0.id)?.activationPolicy == .regular
        }
    ) {
        self.engine = engine
        self.isVirtual = isVirtual
        self.isRegularApp = isRegularApp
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

    /// Apps whose audio can be shared, playing ones first. Paused ones count too: playback
    /// often starts only once the recording runs. An app that records is where the audio goes.
    var candidates: [AudioApp] {
        let playing = Set(engine.apps.map(\.id))
        let apps = engine.processMonitor.activeApps.filter {
            !$0.isRunningInput && !engine.isIgnored(identifier: $0.persistenceIdentifier)
                && (playing.contains($0.id) || isRegularApp($0))
        }
        return apps.filter { playing.contains($0.id) } + apps.filter { !playing.contains($0.id) }
    }

    /// The app to share without asking: the only one that plays.
    var onlyPlayingApp: AudioApp? {
        let playing = Set(engine.apps.map(\.id))
        let apps = candidates.filter { playing.contains($0.id) }
        guard apps.count == 1, let app = apps.first, isRegularApp(app) else { return nil }
        return app
    }

    func start(_ app: AudioApp) throws(Failure) -> AudioDevice {
        if let obstacle { throw obstacle }
        guard let device, let input = engine.inputDevices.first(where: { $0.uid == device.uid }) else {
            throw .noVirtualDevice
        }

        let identifier = app.persistenceIdentifier
        // An app that has not played yet has only its saved output.
        let savedUID = settings.getDeviceRouting(for: identifier)
            .flatMap { uid in engine.outputDevices.contains { $0.uid == uid } ? uid : nil }
        let current = engine.heldMultiOutputs(for: app.id)
            ?? [engine.getDeviceUID(for: app) ?? savedUID ?? engine.deviceVolumeMonitor.defaultDeviceUID].compactMap { $0 }
        let usesSoftwareVolume = engine.outputDevices.contains {
            current == [$0.uid] && $0.uid != device.uid && engine.outputVolumeBackend(for: $0.id) == .software
        }
        guard !usesSoftwareVolume else { throw .softwareVolume }

        settings.appSettings.appAudioShare = AppAudioShareRecord(
            appIdentifier: identifier,
            appName: app.name,
            deviceUID: device.uid,
            selectionMode: settings.getDeviceSelectionMode(for: identifier) ?? .single,
            selectedDeviceUIDs: settings.getSelectedDeviceUIDs(for: identifier) ?? [],
            inputUID: engine.deviceVolumeMonitor.defaultInputDeviceUID,
            lockedInputUID: settings.lockedInputDeviceUID,
            preferredInputUID: settings.preferredInputDeviceUID
        )
        for app in engine.processMonitor.activeApps where app.persistenceIdentifier == identifier {
            engine.setSelectedDeviceUIDs(for: app, to: Set(current).union([device.uid]))
            engine.setDeviceSelectionMode(for: app, to: .multi)
        }
        engine.setLockedInputDevice(input)
        return device
    }

    /// Goes back to what was in use before. Outputs or a microphone changed by hand in the
    /// meantime stay as they are.
    func stop() {
        guard let record = settings.appSettings.appAudioShare else { return }
        settings.appSettings.appAudioShare = nil

        if Self.isStillShared(record, in: settings) {
            // Not only the playing ones: the video has often ended by now.
            let running = engine.processMonitor.activeApps.filter { $0.persistenceIdentifier == record.appIdentifier }
            for app in running {
                // Mode first: the ticked outputs of an app in Single move nothing.
                engine.setDeviceSelectionMode(for: app, to: record.selectionMode)
                engine.setSelectedDeviceUIDs(for: app, to: record.selectedDeviceUIDs)
            }
            if running.isEmpty { Self.restoreOutputs(record, in: settings) }
        }

        guard engine.deviceVolumeMonitor.defaultInputDeviceUID == record.deviceUID else {
            Self.forgetInput(record, in: settings)
            return
        }
        let inputs = engine.prioritySortedInputDevices
        if let input = inputs.first(where: { $0.uid == record.inputUID })
            ?? inputs.first(where: { $0.uid != record.deviceUID }) {
            engine.setLockedInputDevice(input)
            guard input.uid == record.inputUID else { return }
            settings.setLockedInputDeviceUID(record.lockedInputUID)
            settings.setPreferredInputDeviceUID(record.preferredInputUID)
        }
    }

    /// After a crash, before the engine reads the settings.
    static func restoreAfterCrash(in settings: SettingsManager) {
        guard let record = settings.appSettings.appAudioShare else { return }
        settings.appSettings.appAudioShare = nil
        if isStillShared(record, in: settings) { restoreOutputs(record, in: settings) }
        forgetInput(record, in: settings)
    }

    private static func isStillShared(_ record: AppAudioShareRecord, in settings: SettingsManager) -> Bool {
        settings.getDeviceSelectionMode(for: record.appIdentifier) == .multi
            && settings.getSelectedDeviceUIDs(for: record.appIdentifier)?.contains(record.deviceUID) == true
    }

    private static func restoreOutputs(_ record: AppAudioShareRecord, in settings: SettingsManager) {
        settings.setDeviceSelectionMode(for: record.appIdentifier, to: record.selectionMode)
        settings.setSelectedDeviceUIDs(for: record.appIdentifier, to: record.selectedDeviceUIDs)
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
}
