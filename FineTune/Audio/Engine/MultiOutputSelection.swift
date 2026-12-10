// FineTune/Audio/Engine/MultiOutputSelection.swift
import Foundation

enum MultiOutputSelection {
    /// The outputs an app in Multi plays on: its ticked outputs that are connected, sorted
    /// so that a tap's device list compares equal. Nil when the app is not in Multi or
    /// none of them is connected; it follows the default output then.
    static func activeUIDs(mode: DeviceSelectionMode, ticked: Set<String>, isConnected: (String) -> Bool) -> [String]? {
        guard mode == .multi else { return nil }
        let active = ticked.filter(isConnected).sorted()
        return active.isEmpty ? nil : active
    }
}

extension AudioEngine {
    /// The outputs the app's tap is held on while it is in Multi. A change of the default
    /// output does not move such a tap.
    func heldMultiOutputs(for pid: pid_t) -> [String]? {
        MultiOutputSelection.activeUIDs(
            mode: volumeState.getDeviceSelectionMode(for: pid),
            ticked: volumeState.getSelectedDeviceUIDs(for: pid),
            isConnected: { deviceMonitor.device(for: $0) != nil }
        )
    }
}
