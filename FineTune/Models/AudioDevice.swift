// FineTune/Models/AudioDevice.swift
import AppKit
import AudioToolbox

struct AudioDevice: Identifiable, Hashable {
    let id: AudioDeviceID
    let uid: String
    /// The name shown in the app: the user's custom name if one is set, else `systemName`.
    let name: String
    /// The name Core Audio reports.
    let systemName: String
    let icon: NSImage?
    let supportsAutoEQ: Bool

    init(
        id: AudioDeviceID,
        uid: String,
        name: String,
        icon: NSImage?,
        supportsAutoEQ: Bool,
        customName: String? = nil
    ) {
        self.id = id
        self.uid = uid
        self.name = customName ?? name
        self.systemName = name
        self.icon = icon
        self.supportsAutoEQ = supportsAutoEQ
    }

    func hash(into hasher: inout Hasher) {
        hasher.combine(uid)
    }

    // The name is part of equality so that views watching a device list see a rename.
    static func == (lhs: AudioDevice, rhs: AudioDevice) -> Bool {
        lhs.uid == rhs.uid && lhs.name == rhs.name
    }
}
