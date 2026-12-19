import Foundation

// Stopping just one of several idle taps can make macOS route AirPods back
// to the Mac. See adschfr/FineTune-Neo#2.
nonisolated enum SilentTapPolicy {
    static func targets(
        running: Set<pid_t>, playing: Set<pid_t>, silentSince: [pid_t: Date],
        now: Date, removing: pid_t?
    ) -> Set<pid_t> {
        func silent(_ pid: pid_t, for delay: TimeInterval) -> Bool {
            guard let since = silentSince[pid] else { return false }
            return now.timeIntervalSince(since) >= delay
        }

        if let removing {
            // Invalidation will stop this tap even if the group delay hasn't elapsed.
            let others = running.subtracting([removing])
            guard others.isDisjoint(with: playing) else { return [] }
            return others.filter { silentSince[$0] != nil }
        }
        if !running.isDisjoint(with: playing) {
            // Allow one monitor interval for short gaps between tracks.
            return running.subtracting(playing).filter { silent($0, for: 2) }
        }
        return running.allSatisfy { silent($0, for: 10) } ? running : []
    }
}
