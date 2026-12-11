// FineTuneTests/OutputsInUseElsewhereTests.swift
import Testing
@testable import FineTune

@Suite("Outputs in use by another device")
struct OutputsInUseElsewhereTests {
    @Test("A hidden Bluetooth output is one another device owns")
    func hiddenBluetoothOutput() {
        #expect(AudioDeviceMonitor.isOutputInUseElsewhere(isHidden: true, isBluetooth: true, hasOutput: true))
    }

    @Test("A Bluetooth output that is not hidden is in the normal list")
    func visibleBluetoothOutput() {
        #expect(!AudioDeviceMonitor.isOutputInUseElsewhere(isHidden: false, isBluetooth: true, hasOutput: true))
    }

    @Test("A hidden utility device stays out of every list")
    func hiddenUtilityDevice() {
        #expect(!AudioDeviceMonitor.isOutputInUseElsewhere(isHidden: true, isBluetooth: false, hasOutput: true))
    }

    @Test("A hidden Bluetooth microphone is not an output")
    func hiddenBluetoothInput() {
        #expect(!AudioDeviceMonitor.isOutputInUseElsewhere(isHidden: true, isBluetooth: true, hasOutput: false))
    }

    @Test("IOBluetooth's lower-case address becomes Core Audio's output UID")
    func outputUIDFromLowerCaseAddress() {
        #expect(AudioDeviceMonitor.bluetoothOutputUID(forAddress: "a1-b2-c3-d4-e5-f6") == "A1-B2-C3-D4-E5-F6:output")
    }

    @Test("An address written with colons gets dashes")
    func outputUIDFromColonAddress() {
        #expect(AudioDeviceMonitor.bluetoothOutputUID(forAddress: "a1:b2:c3:d4:e5:f6") == "A1-B2-C3-D4-E5-F6:output")
    }
}
