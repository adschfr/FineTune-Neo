// FineTune/Models/PairedBluetoothDevice.swift
import AppKit

/// A Bluetooth device that is paired with macOS but not currently connected.
/// These devices are not visible in the CoreAudio HAL.
struct PairedBluetoothDevice: Identifiable, Hashable {
    /// MAC address string "XX:XX:XX:XX:XX:XX" — stable identity across sessions
    let id: String
    let name: String
    let icon: NSImage?

    nonisolated private static func mac(_ address: String) -> String? {
        let value = address.replacingOccurrences(of: "-", with: ":").lowercased()
        let parts = value.split(separator: ":", omittingEmptySubsequences: false)
        guard parts.count == 6, parts.allSatisfy({ $0.count == 2 && $0.allSatisfy(\.isHexDigit) }) else { return nil }
        return value
    }

    nonisolated private static func outputAddress(_ uid: String) -> String? {
        let suffix = ":output"
        return mac(uid.lowercased().hasSuffix(suffix) ? String(uid.dropLast(suffix.count)) : uid)
    }

    var visibilityKey: String { Self.mac(id) ?? id }

    static func listed(_ paired: [Self], outputs: [AudioDevice], hidden: Set<String>, editing: Bool) -> [Self] {
        let connected = Set(outputs.compactMap { outputAddress($0.uid) })
        return paired.filter {
            !connected.contains($0.visibilityKey) && (editing || !hidden.contains($0.visibilityKey))
        }
    }

    nonisolated static func matches(_ address: String, outputUID: String) -> Bool {
        guard let value = mac(address) else { return false }
        return outputAddress(outputUID) == value
    }

    /// An opaque UID needs confirmation from IOBluetooth before selection.
    func candidate(in outputs: [AudioDevice], previous: [AudioDevice],
                   isBluetooth: (AudioDevice) -> Bool) -> AudioDevice? {
        if let match = outputs.first(where: { Self.matches(id, outputUID: $0.uid) }) { return match }
        let named = outputs.filter { $0.systemName == name }
        guard !name.isEmpty, named.count == 1, let output = named.first,
              !previous.contains(where: { $0.uid == output.uid }),
              Self.outputAddress(output.uid) == nil, !output.uid.lowercased().hasSuffix(":input"),
              isBluetooth(output) else { return nil }
        return output
    }

    func hash(into hasher: inout Hasher) { hasher.combine(id) }
    static func == (lhs: Self, rhs: Self) -> Bool { lhs.id == rhs.id }
}
