import AudioToolbox

@MainActor
protocol AudioDeviceProviding: AnyObject {
    var outputDevices: [AudioDevice] { get }
    var inputDevices: [AudioDevice] { get }

    var onDeviceDisconnected: ((_ uid: String, _ name: String) -> Void)? { get set }
    var onDeviceConnected: ((_ uid: String, _ name: String) -> Void)? { get set }
    var onInputDeviceDisconnected: ((_ uid: String, _ name: String) -> Void)? { get set }
    var onInputDeviceConnected: ((_ uid: String, _ name: String) -> Void)? { get set }

    func device(for uid: String) -> AudioDevice?
    func device(for id: AudioDeviceID) -> AudioDevice?
    func inputDevice(for uid: String) -> AudioDevice?

    /// True for a display output that is in Core Audio but left out of `outputDevices`
    /// because macOS no longer lists its screen.
    func isOutputOfAbsentDisplay(_ uid: String) -> Bool

    /// Outputs that are in Core Audio but left out of `outputDevices` because they accept
    /// IO and deliver none (see `OutputClockProbe`). They count as disconnected.
    var stalledOutputUIDs: Set<String> { get }
    /// Marks or clears a stalled output. The device leaves or rejoins `outputDevices`
    /// through the normal disconnect and connect callbacks.
    func setOutputStalled(_ uid: String, _ stalled: Bool)
    /// Core Audio ID and name of a stalled output, for probing it again.
    func stalledOutput(for uid: String) -> AudioDevice?

    /// Rebuilds the device lists after a custom device name was set or cleared.
    func customNamesChanged()
    /// Bluetooth outputs that are connected but hidden because another device owns them.
    var outputsInUseElsewhere: [AudioDevice] { get }
    /// UIDs of listed Bluetooth outputs another device has just taken. macOS keeps them
    /// listed, and the default, while it waits to see whether the Mac wants them back.
    var outputsOwnedElsewhere: Set<String> { get }
    /// Called when a listed Bluetooth output is taken by another device (`false`) or comes
    /// back to this Mac (`true`).
    var onOutputOwnershipChanged: ((_ uid: String, _ ownedHere: Bool) -> Void)? { get set }
    /// Re-reads the device list after a Bluetooth audio device connected or disconnected.
    func bluetoothConnectionsChanged()

    func start()
    func stop()
}

extension AudioDeviceProviding {
    // Default for providers that do not hide display outputs
    func isOutputOfAbsentDisplay(_ uid: String) -> Bool { false }
    // Defaults for providers that do not hide stalled outputs
    var stalledOutputUIDs: Set<String> { [] }
    func setOutputStalled(_ uid: String, _ stalled: Bool) {}
    func stalledOutput(for uid: String) -> AudioDevice? { nil }
    // Default for providers that do not apply custom names
    func customNamesChanged() {}
    var outputsInUseElsewhere: [AudioDevice] { [] }
    var outputsOwnedElsewhere: Set<String> { [] }
    var onOutputOwnershipChanged: ((_ uid: String, _ ownedHere: Bool) -> Void)? {
        get { nil }
        set {}
    }
    func bluetoothConnectionsChanged() {}
}
