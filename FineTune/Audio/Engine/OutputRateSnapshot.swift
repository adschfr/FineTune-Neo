import AudioToolbox

/// Output rates are shared by all taps on a device for one health check.
struct OutputRateSnapshot {
    private var rates: [AudioDeviceID: Double] = [:]

    mutating func rate(for id: AudioDeviceID, read: (AudioDeviceID) -> Double? = { try? $0.readNominalSampleRate() }) -> Double? {
        if let rate = rates[id] { return rate }
        guard let rate = read(id), rate > 0 else { return nil }
        rates[id] = rate
        return rate
    }
}
