// FineTune/Audio/Monitors/HeadphoneControlsMonitor.swift
import CoreAudio
import Foundation
import IOBluetooth
import os

/// AirPods noise control. The values are Core Audio's private listening-mode property
/// ('lstm') on the headphones' output device, which also accepts them: 1 off, 2 noise
/// cancellation, 3 transparency, 4 adaptive. Measured on AirPods Pro 3, macOS 27.2, where
/// off is refused (the Sound menu does not offer it either).
enum ListeningMode: UInt32, CaseIterable, Identifiable, Sendable {
    case off = 1
    case noiseCancellation = 2
    case transparency = 3
    case adaptive = 4

    var id: UInt32 { rawValue }

    var title: String {
        switch self {
        case .off: "Off"
        case .noiseCancellation: "Noise Cancellation"
        case .transparency: "Transparency"
        case .adaptive: "Adaptive"
        }
    }

    var symbol: String {
        switch self {
        case .off: "person"
        case .noiseCancellation: "person.fill"
        case .transparency: "person.and.background.dotted"
        case .adaptive: "person.and.background.striped.horizontal"
        }
    }

    /// The modes to offer, from the device's mode mask ('lsms'). AirPods Pro 3 report 7
    /// and offer noise cancellation, transparency and adaptive, so bit n is read as mode
    /// n + 2. Without the mask, the two modes every noise-cancelling model has. In the
    /// Sound menu's order: transparency, adaptive, noise cancellation.
    static func available(fromMask mask: UInt32?) -> [ListeningMode] {
        let fallback: [ListeningMode] = [.transparency, .noiseCancellation]
        guard let mask else { return fallback }
        let modes = [ListeningMode.transparency, .adaptive, .noiseCancellation].filter {
            mask & (1 << ($0.rawValue - 2)) != 0
        }
        return modes.isEmpty ? fallback : modes
    }
}

/// Battery levels of Bluetooth headphones, in percent (nil when not reported).
struct HeadphoneBattery: Equatable, Sendable {
    var left: Int?
    var right: Int?
    var caseLevel: Int?
    var single: Int?

    /// Symbol and percent for each known part, in the Sound menu's order: left, right, case.
    /// AirPods Pro get the Pro symbols; one battery (over-ear models) a headphones symbol.
    func parts(pro: Bool) -> [(symbol: String, percent: Int)] {
        var parts: [(symbol: String, percent: Int)] = []
        if let left { parts.append((pro ? "airpodpro.left" : "airpod.left", left)) }
        if let right { parts.append((pro ? "airpodpro.right" : "airpod.right", right)) }
        if parts.isEmpty, let single { parts.append(("headphones", single)) }
        if let caseLevel { parts.append((pro ? "airpodspro.chargingcase.wireless.fill" : "airpods.chargingcase.fill", caseLevel)) }
        return parts
    }

    /// "L 80% · R 87% · Case 39%", or nil when nothing is known.
    var text: String? {
        var parts: [String] = []
        if let left { parts.append("L \(left)%") }
        if let right { parts.append("R \(right)%") }
        if parts.isEmpty, let single { parts.append("\(single)%") }
        if let caseLevel { parts.append("Case \(caseLevel)%") }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }
}

/// Noise control and battery of the listed Bluetooth headphones, for their rows in the
/// popup. Refreshed when the popup opens; the listening mode also follows changes made
/// elsewhere (the Sound menu, a press on the stem) while it is shown.
@Observable
@MainActor
final class HeadphoneControlsMonitor {
    private(set) var listeningModes: [String: ListeningMode] = [:]
    private(set) var availableModes: [String: [ListeningMode]] = [:]
    private(set) var batteries: [String: HeadphoneBattery] = [:]

    nonisolated static let listeningModeSelector: AudioObjectPropertySelector = 0x6C73_746D // 'lstm'
    nonisolated static let listeningModeMaskSelector: AudioObjectPropertySelector = 0x6C73_6D73 // 'lsms'

    @ObservationIgnored private var modeListeners: [AudioDeviceID: (uid: String, block: AudioObjectPropertyListenerBlock)] = [:]
    @ObservationIgnored private let logger = Logger(subsystem: Bundle.main.bundleIdentifier ?? "FineTune", category: "HeadphoneControls")
    private nonisolated static let bluetoothQueue = DispatchQueue(label: "FineTune.HeadphoneControls.bluetooth")

    /// Reads the mode and battery of the given outputs and follows their mode.
    func refresh(outputs: [AudioDevice]) {
        let headphones = outputs.filter { Self.readUInt32($0.id, Self.listeningModeSelector) != nil }
        let ids = Set(headphones.map(\.id))
        for deviceID in Set(modeListeners.keys).subtracting(ids) { removeModeListener(deviceID) }
        for device in headphones {
            readMode(device.id, uid: device.uid)
            if modeListeners[device.id] == nil { addModeListener(device.id, uid: device.uid) }
        }
        let uids = Set(headphones.map(\.uid))
        listeningModes = listeningModes.filter { uids.contains($0.key) }
        availableModes = availableModes.filter { uids.contains($0.key) }
        refreshBatteries(uids: Array(uids))
    }

    /// Reads the battery again, for a popup that stays open (macOS updates it every few
    /// minutes from the headphones' reports).
    func refreshBatteries(outputs: [AudioDevice]) {
        let uids = outputs.filter { Self.readUInt32($0.id, Self.listeningModeSelector) != nil }.map(\.uid)
        guard !uids.isEmpty else { return }
        refreshBatteries(uids: uids)
    }

    /// Sets the headphones' noise control. The listener picks up the result.
    func setListeningMode(_ mode: ListeningMode, for device: AudioDevice) {
        var address = Self.address(Self.listeningModeSelector)
        var value = mode.rawValue
        let status = AudioObjectSetPropertyData(device.id, &address, 0, nil, UInt32(MemoryLayout<UInt32>.size), &value)
        if status != noErr {
            logger.warning("Could not set \(device.name, privacy: .public) to \(mode.title, privacy: .public): \(status)")
        }
        readMode(device.id, uid: device.uid)
    }

    // MARK: - Listening mode

    private func readMode(_ deviceID: AudioDeviceID, uid: String) {
        guard let raw = Self.readUInt32(deviceID, Self.listeningModeSelector) else { return }
        listeningModes[uid] = ListeningMode(rawValue: raw)
        availableModes[uid] = ListeningMode.available(fromMask: Self.readUInt32(deviceID, Self.listeningModeMaskSelector))
    }

    private func addModeListener(_ deviceID: AudioDeviceID, uid: String) {
        var address = Self.address(Self.listeningModeSelector)
        let block: AudioObjectPropertyListenerBlock = { [weak self] _, _ in
            Task { @MainActor [weak self] in self?.readMode(deviceID, uid: uid) }
        }
        guard AudioObjectAddPropertyListenerBlock(deviceID, &address, .main, block) == noErr else { return }
        modeListeners[deviceID] = (uid, block)
    }

    private func removeModeListener(_ deviceID: AudioDeviceID) {
        guard let entry = modeListeners.removeValue(forKey: deviceID) else { return }
        var address = Self.address(Self.listeningModeSelector)
        AudioObjectRemovePropertyListenerBlock(deviceID, &address, .main, entry.block)
    }

    // MARK: - Battery

    /// IOBluetooth's private battery properties, which macOS keeps from the headphones'
    /// reports (the same numbers System Information shows).
    private func refreshBatteries(uids: [String]) {
        Task { [weak self] in
            let found = await Self.readBatteries(uids: uids)
            guard let self else { return }
            if found != self.batteries {
                self.logger.info("Battery read for \(found.count) of \(uids.count) headphones")
                self.batteries = found
            }
        }
    }

    private nonisolated static func readBatteries(uids: [String]) async -> [String: HeadphoneBattery] {
        await withCheckedContinuation { continuation in
            bluetoothQueue.async {
                var found: [String: HeadphoneBattery] = [:]
                autoreleasepool {
                    for uid in uids {
                        guard let address = bluetoothAddress(fromOutputUID: uid),
                              let device = IOBluetoothDevice(addressString: address),
                              device.isConnected() else { continue }
                        let battery = HeadphoneBattery(
                            left: percent(device, "batteryPercentLeft"),
                            right: percent(device, "batteryPercentRight"),
                            caseLevel: percent(device, "batteryPercentCase"),
                            single: percent(device, "batteryPercentSingle")
                        )
                        if battery.text != nil { found[uid] = battery }
                    }
                }
                continuation.resume(returning: found)
            }
        }
    }

    private nonisolated static func percent(_ device: IOBluetoothDevice, _ key: String) -> Int? {
        guard device.responds(to: NSSelectorFromString(key)),
              let value = (device.value(forKey: key) as? NSNumber)?.intValue,
              (1...100).contains(value) else { return nil }
        return value
    }

    /// "AA-BB-CC-DD-EE-FF:output" → "aa-bb-cc-dd-ee-ff".
    nonisolated static func bluetoothAddress(fromOutputUID uid: String) -> String? {
        guard uid.hasSuffix(":output") else { return nil }
        let address = String(uid.dropLast(":output".count))
        let parts = address.split(separator: "-")
        guard parts.count == 6, parts.allSatisfy({ $0.count == 2 && $0.allSatisfy(\.isHexDigit) }) else { return nil }
        return address.lowercased()
    }

    // MARK: - Core Audio

    private nonisolated static func address(_ selector: AudioObjectPropertySelector) -> AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(mSelector: selector, mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
    }

    private nonisolated static func readUInt32(_ deviceID: AudioDeviceID, _ selector: AudioObjectPropertySelector) -> UInt32? {
        var address = address(selector)
        guard AudioObjectHasProperty(deviceID, &address) else { return nil }
        var value: UInt32 = 0
        var size = UInt32(MemoryLayout<UInt32>.size)
        guard AudioObjectGetPropertyData(deviceID, &address, 0, nil, &size, &value) == noErr else { return nil }
        return value
    }
}
