// FineTune/Audio/Engine/RoutingQueue.swift

/// When HDMI returns during a disconnect, the reconnect must see taps that
/// the first pass has yet to move to fallback. Only adjacent default changes
/// can share a pass because they read the latest route when they start.
@MainActor
final class RoutingQueue {
    private var tail: Task<Void, Never>?
    private var revision: UInt64 = 0
    private var pendingDefault: UInt64?

    func enqueue(followsDefault: Bool = false, _ pass: @escaping @MainActor () async -> Void) {
        if followsDefault, pendingDefault != nil { return }
        revision &+= 1
        let id = revision
        let previous = tail
        let next = Task { @MainActor in
            await previous?.value
            if pendingDefault == id { pendingDefault = nil }
            await pass()
            if revision == id { tail = nil }
        }
        tail = next
        pendingDefault = followsDefault ? id : nil
    }

    func drain() async {
        while let tail { await tail.value }
    }
}
