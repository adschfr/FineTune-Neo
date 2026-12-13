// FineTune/Models/PairedBluetoothDevice.swift
import AppKit

/// A Bluetooth device that is paired with macOS but not currently connected.
/// These devices are not visible in the CoreAudio HAL.
struct PairedBluetoothDevice: Identifiable, Hashable {
    /// MAC address string "XX:XX:XX:XX:XX:XX" — stable identity across sessions
    let id: String
    let name: String
    let icon: NSImage?

    /// Core Audio's UID for this device's output once it is connected.
    var outputUID: String { Self.outputUID(forAddress: id) }

    /// Core Audio names a Bluetooth output by its address in upper case with dashes,
    /// plus ":output", e.g. "A1-B2-C3-D4-E5-F6:output".
    nonisolated static func outputUID(forAddress address: String) -> String {
        address.uppercased().replacingOccurrences(of: ":", with: "-") + ":output"
    }

    /// The same name with a different display name, keeping the address and icon.
    func renamed(_ name: String) -> PairedBluetoothDevice {
        PairedBluetoothDevice(id: id, name: name, icon: icon)
    }

    func hash(into hasher: inout Hasher) { hasher.combine(id) }
    static func == (lhs: Self, rhs: Self) -> Bool { lhs.id == rhs.id }
}
