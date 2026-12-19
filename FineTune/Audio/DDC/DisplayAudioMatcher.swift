import Foundation

nonisolated enum DisplayAudioMatcher {
    /// Connecting by enumeration order can send volume changes to the wrong display.
    static func matches(outputs: [(uid: String, name: String, transport: TransportType)],
                        displays: [(prefix: String?, name: String)]) -> [Int: Int] {
        func normalized(_ name: String) -> String {
            name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        }

        let candidates = displays.map { display in
            if let prefix = display.prefix {
                let ids = outputs.indices.filter { outputs[$0].uid.lowercased().hasPrefix(prefix.lowercased() + "-") }
                if !ids.isEmpty { return ids }
            }
            let name = normalized(display.name)
            guard !name.isEmpty, name != "external display" else { return [] }
            return outputs.indices.filter { normalized(outputs[$0].name) == name }
        }
        var result: [Int: Int] = [:]
        for (index, options) in candidates.enumerated() {
            guard options.count == 1, let output = options.first,
                  candidates.filter({ $0.contains(output) }).count == 1 else { continue }
            result[output] = index
        }
        // Some docks expose neither the EDID prefix nor the display name.
        let remaining = displays.indices.filter { !result.values.contains($0) }
        if remaining.count == 1, let display = remaining.first, candidates[display].isEmpty {
            let ports = outputs.indices.filter {
                result[$0] == nil && [.hdmi, .displayPort, .thunderbolt].contains(outputs[$0].transport)
            }
            if ports.count == 1, let port = ports.first { result[port] = display }
        }
        return result
    }
}
