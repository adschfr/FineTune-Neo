// FineTune/Audio/Monitors/BluetoothDeviceMonitor.swift
import AppKit
import IOBluetooth
import os

/// Discovers paired Bluetooth audio devices: the disconnected ones (to connect them) and the
/// connected ones (to find outputs another device took over). Initiates connections.
/// All IOBluetooth interaction is isolated here — no other file imports IOBluetooth.
///
/// All IOBluetooth calls are dispatched to a dedicated serial queue (`btQueue`) to
/// serialize Mach port IPC and avoid the cooperative thread pool used by Task.detached.
@Observable
@MainActor
final class BluetoothDeviceMonitor {

    // MARK: - Published State

    /// Whether the Bluetooth hardware is powered on.
    private(set) var isBluetoothOn: Bool = false

    /// Paired-but-disconnected audio BT devices, sorted by name.
    private(set) var pairedDevices: [PairedBluetoothDevice] = []

    /// Addresses of connected Bluetooth audio outputs, as IOBluetooth writes them. A connected
    /// output that Core Audio hides belongs to another device for now (AirPods on the phone).
    private(set) var connectedAudioAddresses: Set<String> = []

    /// Called when `connectedAudioAddresses` changes.
    @ObservationIgnored var onConnectedAudioAddressesChanged: (() -> Void)?

    /// MAC addresses currently in-flight (spinner shown).
    private(set) var connectingIDs: Set<String> = []

    /// Inline error messages keyed by MAC address.
    private(set) var connectionErrors: [String: String] = [:]

    // MARK: - Private

    private let logger = Logger(
        subsystem: Bundle.main.bundleIdentifier ?? "com.finetuneapp.FineTune",
        category: "BluetoothDeviceMonitor"
    )

    /// Dedicated serial queue for all IOBluetooth IPC.
    /// Serializes calls to avoid concurrent Mach port access and provides a stable
    /// thread context (unlike Task.detached which uses the cooperative thread pool).
    private nonisolated static let btQueue = DispatchQueue(label: "com.finetuneapp.bluetooth")

    /// Pending timeout tasks keyed by MAC address.
    private var timeoutTasks: [String: Task<Void, Never>] = [:]

    /// Error auto-clear tasks keyed by MAC address.
    private var errorClearTasks: [String: Task<Void, Never>] = [:]

    /// In-flight refresh task — cancelled on each new refresh to avoid stacking.
    private var refreshTask: Task<Void, Never>?

    private let connectTimeoutSeconds: Double = 12

    // MARK: - A2DP / HFP SDP UUIDs

    private nonisolated(unsafe) static let a2dpSinkUUID = IOBluetoothSDPUUID(uuid16: 0x110B)!
    private nonisolated(unsafe) static let hfpUUID = IOBluetoothSDPUUID(uuid16: 0x111E)!

    // Read from the nonisolated deinit to call removeObserver.
    @ObservationIgnored private nonisolated(unsafe) var powerOnObserver: NSObjectProtocol?
    @ObservationIgnored private nonisolated(unsafe) var powerOffObserver: NSObjectProtocol?

    // MARK: - Lifecycle

    deinit {
        if let powerOnObserver { NotificationCenter.default.removeObserver(powerOnObserver) }
        if let powerOffObserver { NotificationCenter.default.removeObserver(powerOffObserver) }
    }

    func start() {
        powerOnObserver = NotificationCenter.default.addObserver(
            forName: NSNotification.Name("IOBluetoothHostControllerPoweredOnNotification"),
            object: nil,
            queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.refresh()
            }
        }

        powerOffObserver = NotificationCenter.default.addObserver(
            forName: NSNotification.Name("IOBluetoothHostControllerPoweredOffNotification"),
            object: nil,
            queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.refresh()
            }
        }

        refresh()
    }

    // MARK: - Refresh

    /// Rebuilds `pairedDevices` from the current IOBluetooth snapshot.
    /// Call on popup-appear and after any CoreAudio device list change.
    func refresh() {
        refreshTask?.cancel()
        refreshTask = Task {
            let powered = await Self.runOnBTQueue {
                IOBluetoothHostController.default()?.powerState == kBluetoothHCIPowerStateON
            }
            guard !Task.isCancelled else { return }

            isBluetoothOn = powered

            guard powered else {
                pairedDevices = []
                setConnectedAudioAddresses([])
                return
            }

            let connectingSnapshot = connectingIDs
            let (rawDevices, connected) = await Self.runOnBTQueue {
                (Self.fetchPairedAudioDevices(excludingConnectingIDs: connectingSnapshot),
                 Self.fetchConnectedAudioAddresses())
            }
            guard !Task.isCancelled else { return }

            setConnectedAudioAddresses(connected)

            let devices = rawDevices.map { raw in
                PairedBluetoothDevice(
                    id: raw.mac,
                    name: raw.name,
                    icon: NSImage(
                        systemSymbolName: raw.iconName,
                        accessibilityDescription: raw.name
                    )
                )
            }
            pairedDevices = devices
            logger.debug("Paired BT audio devices: \(devices.count)")
        }
    }

    private func setConnectedAudioAddresses(_ addresses: Set<String>) {
        guard addresses != connectedAudioAddresses else { return }
        connectedAudioAddresses = addresses
        onConnectedAudioAddressesChanged?()
    }

    // MARK: - Connect

    /// Initiates a Bluetooth connection for the given paired device.
    func connect(device: PairedBluetoothDevice) {
        let mac = device.id
        guard !connectingIDs.contains(mac) else { return }

        logger.info("Connecting to \(device.name) (\(mac))")

        connectingIDs.insert(mac)
        connectionErrors.removeValue(forKey: mac)

        Task {
            let result = await Self.runOnBTQueue {
                guard let btDevice = IOBluetoothDevice(addressString: mac) else {
                    return kIOReturnNotFound
                }
                return btDevice.openConnection()
            }

            if result != kIOReturnSuccess {
                logger.error("\(device.name): openConnection failed (IOReturn \(result))")
                finishConnecting(mac: mac, error: String(localized: "Couldn't connect"))
                return
            }

            // openConnection() is asynchronous — success detected when the device
            // appears in CoreAudio and notifyDeviceAppearedInCoreAudio() is called.
            startConnectTimeout(mac: mac, name: device.name)
        }
    }

    /// Disconnects a connected device and connects it again. macOS then routes to it without
    /// asking what other devices play on it. Returns whether it is connected again.
    ///
    /// The link stays up for about 2 s after the device already counts as disconnected
    /// (AirPods Pro, macOS 27.2). A connection opened in that time reports success and dies
    /// with the old link, so this waits, checks that the connection lasts and tries again.
    func reconnect(address: String) async -> Bool {
        let connected = await Self.runOnBTQueue { () -> Bool in
            guard let device = IOBluetoothDevice(addressString: address) else { return false }
            if device.isConnected() { device.closeConnection() }
            for _ in 1...3 {
                Thread.sleep(forTimeInterval: 2.5)
                guard device.openConnection() == kIOReturnSuccess else { continue }
                Thread.sleep(forTimeInterval: 0.5)
                if device.isConnected() { return true }
            }
            return false
        }
        if !connected { logger.error("Could not connect the Bluetooth device again") }
        return connected
    }

    /// Called when a new CoreAudio output device appears.
    /// Always refreshes the paired list so auto-connected devices (not initiated
    /// via FineTune) are removed. If a FineTune-initiated connection is in flight,
    /// clears the connecting state for devices that succeeded.
    func notifyDeviceAppearedInCoreAudio() {
        if !connectingIDs.isEmpty {
            Task {
                let stillDisconnected = await Self.runOnBTQueue {
                    let allPaired = IOBluetoothDevice.pairedDevices() as? [IOBluetoothDevice] ?? []
                    return Set(allPaired.filter { !$0.isConnected() }.compactMap { $0.addressString })
                }

                // Clear connecting state for devices that actually connected
                for mac in connectingIDs {
                    if !stillDisconnected.contains(mac) {
                        logger.debug("Device \(mac) connected; clearing in-flight state")
                        timeoutTasks[mac]?.cancel()
                        timeoutTasks.removeValue(forKey: mac)
                        connectingIDs.remove(mac)
                        pairedDevices.removeAll { $0.id == mac }
                    }
                }

                refresh()
            }
        } else {
            // Auto-connected device (not via FineTune) — still need to refresh
            // so the device is removed from the paired list.
            refresh()
        }
    }

    func confirmsConnection(address: String, name: String) async -> Bool {
        await Self.runOnBTQueue {
            guard let all = IOBluetoothDevice.pairedDevices() as? [IOBluetoothDevice] else { return false }
            let named = all.filter { $0.name == name }
            return named.count == 1 && named[0].addressString == address && named[0].isConnected()
        }
    }

    // MARK: - IOBluetooth Queue Helper

    /// Runs a closure on the dedicated Bluetooth serial queue and returns the result.
    /// Bridges DispatchQueue → Swift concurrency via `withCheckedContinuation`.
    private nonisolated static func runOnBTQueue<T: Sendable>(
        _ work: @Sendable @escaping () -> T
    ) async -> T {
        await withCheckedContinuation { continuation in
            btQueue.async {
                autoreleasepool {
                    continuation.resume(returning: work())
                }
            }
        }
    }

    // MARK: - Background IOBluetooth Work

    /// Sendable snapshot of a paired device — transfers safely across actor boundaries.
    nonisolated struct RawPairedDevice: Sendable, Equatable {
        let mac: String
        let name: String
        let iconName: String
    }

    /// Runs on btQueue. Returns filtered, sorted paired audio devices.
    private nonisolated static func fetchPairedAudioDevices(
        excludingConnectingIDs connectingIDs: Set<String>
    ) -> [RawPairedDevice] {
        guard let all = IOBluetoothDevice.pairedDevices() as? [IOBluetoothDevice] else {
            return []
        }

        var found: [RawPairedDevice] = []

        for device in all {
            guard !device.isConnected() else { continue }

            let mac = device.addressString ?? ""
            guard !mac.isEmpty else { continue }
            guard !connectingIDs.contains(mac) else { continue }

            // The Class of Device is stored with the pairing, so it is there for a
            // disconnected device and costs no lookup. The cached SDP records can be missing
            // after a restart, which used to drop headphones from the list until they had
            // connected once. Ask for the records only when the class does not already say
            // audio output, e.g. for a device that reports no class.
            let minor = UInt32(device.deviceClassMinor)
            let isOutputByClass = isAudioOutputClass(major: UInt32(device.deviceClassMajor), minor: minor)
            guard isOutputByClass
                || device.getServiceRecord(for: a2dpSinkUUID) != nil
                || device.getServiceRecord(for: hfpUUID) != nil else { continue }

            let name = device.name ?? mac
            found.append(RawPairedDevice(
                mac: mac,
                name: name,
                iconName: suggestedIconName(for: name, audioMinorClass: isOutputByClass ? minor : nil)
            ))
        }

        return orderedUnique(found)
    }

    /// Runs on btQueue. Addresses of the connected paired devices that can play sound.
    private nonisolated static func fetchConnectedAudioAddresses() -> Set<String> {
        guard let all = IOBluetoothDevice.pairedDevices() as? [IOBluetoothDevice] else {
            return []
        }
        var found = Set<String>()
        for device in all where device.isConnected() {
            guard let mac = device.addressString, !mac.isEmpty else { continue }
            guard isAudioOutputClass(major: UInt32(device.deviceClassMajor), minor: UInt32(device.deviceClassMinor))
                || device.getServiceRecord(for: a2dpSinkUUID) != nil else { continue }
            found.insert(mac)
        }
        return found
    }

    /// True when the Class of Device names audio hardware that can play sound: major class
    /// Audio/Video, except the minor classes without a speaker.
    nonisolated static func isAudioOutputClass(major: UInt32, minor: UInt32) -> Bool {
        major == audioVideoMajorClass && !audioMinorClassesWithoutSpeaker.contains(minor)
    }

    /// One entry per address, sorted by name and then by address, so two devices with the
    /// same name keep their order from one refresh to the next.
    nonisolated static func orderedUnique(_ devices: [RawPairedDevice]) -> [RawPairedDevice] {
        var seen = Set<String>()
        return devices
            .filter { seen.insert($0.mac.uppercased()).inserted }
            .sorted { a, b in
                switch a.name.localizedCaseInsensitiveCompare(b.name) {
                case .orderedAscending: true
                case .orderedDescending: false
                case .orderedSame: a.mac.uppercased() < b.mac.uppercased()
                }
            }
    }

    /// Pure function — safe to call from any thread. Known product names win; otherwise the
    /// audio minor class, when known, tells speakers from headphones.
    nonisolated static func suggestedIconName(for name: String, audioMinorClass: UInt32? = nil) -> String {
        if name.contains("AirPods Pro") { return "airpodspro" }
        if name.contains("AirPods Max") { return "airpodsmax" }
        if name.contains("AirPods") { return "airpods.gen3" }
        if name.contains("HomePod mini") { return "homepodmini" }
        if name.contains("HomePod") { return "homepod" }
        if name.contains("Beats") { return "beats.headphones" }
        switch audioMinorClass {
        case 0x05, 0x07, 0x0A: return "hifispeaker"   // loudspeaker, portable audio, HiFi
        case 0x08: return "car"                        // car audio
        case 0x0F: return "tv"                         // video display and loudspeaker
        default: return "headphones"
        }
    }

    // Bluetooth Assigned Numbers, Class of Device
    private nonisolated static let audioVideoMajorClass: UInt32 = 0x04
    /// Microphone, VCR, video camera, camcorder, video monitor
    private nonisolated static let audioMinorClassesWithoutSpeaker: Set<UInt32> = [0x04, 0x0B, 0x0C, 0x0D, 0x0E]

    // MARK: - Private Helpers

    private func startConnectTimeout(mac: String, name: String) {
        timeoutTasks[mac]?.cancel()
        timeoutTasks[mac] = Task { [weak self, connectTimeoutSeconds] in
            try? await Task.sleep(for: .seconds(connectTimeoutSeconds))
            guard !Task.isCancelled else { return }
            self?.logger.warning("\(name) connect timeout after \(connectTimeoutSeconds)s")
            self?.finishConnecting(mac: mac, error: String(localized: "Connection timed out"))
        }
    }

    private func finishConnecting(mac: String, error: String?) {
        timeoutTasks[mac]?.cancel()
        timeoutTasks.removeValue(forKey: mac)
        connectingIDs.remove(mac)

        if let error {
            connectionErrors[mac] = error
            scheduleErrorClear(mac: mac)
        }

        refresh()
    }

    private func scheduleErrorClear(mac: String) {
        errorClearTasks[mac]?.cancel()
        errorClearTasks[mac] = Task { [weak self] in
            try? await Task.sleep(for: .seconds(4))
            guard !Task.isCancelled else { return }
            self?.connectionErrors.removeValue(forKey: mac)
        }
    }

}
