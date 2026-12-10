// FineTuneTests/PairedDeviceNameTests.swift
import Foundation
import Testing
@testable import FineTune

@Suite("Paired device output UIDs")
struct PairedDeviceOutputUIDTests {
    @Test("A colon or lower-case dashed address gives Core Audio's output UID")
    func outputUIDFormats() {
        #expect(PairedBluetoothDevice.outputUID(forAddress: "a1:b2:c3:d4:e5:f6") == "A1-B2-C3-D4-E5-F6:output")
        #expect(PairedBluetoothDevice.outputUID(forAddress: "a1-b2-c3-d4-e5-f6") == "A1-B2-C3-D4-E5-F6:output")
    }
}

@MainActor
@Suite("Paired device display names")
struct PairedDeviceDisplayNameTests {
    private let uid = "A1-B2-C3-D4-E5-F6:output"

    private func makeManager() -> SettingsManager {
        SettingsManager(directory: FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString))
    }

    private func paired() -> PairedBluetoothDevice {
        PairedBluetoothDevice(id: "a1-b2-c3-d4-e5-f6", name: "AirPods Pro", icon: nil)
    }

    @Test("Without a custom name the Bluetooth name is shown")
    func bluetoothName() {
        #expect(makeManager().pairedDeviceDisplayName(for: paired()) == "AirPods Pro")
    }

    @Test("A custom name set for the output is shown under Paired too")
    func customName() {
        let m = makeManager()
        m.setDeviceCustomName(for: uid, to: "Pods")
        #expect(m.pairedDeviceDisplayName(for: paired()) == "Pods")
        m.setDeviceCustomName(for: uid, to: nil)
        #expect(m.pairedDeviceDisplayName(for: paired()) == "AirPods Pro")
    }
}
