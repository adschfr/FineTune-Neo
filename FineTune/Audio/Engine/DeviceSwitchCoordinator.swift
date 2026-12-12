// FineTune/Audio/Engine/DeviceSwitchCoordinator.swift

/// Serializes changes to one tap. The running task owns the secondary resources
/// until it has either promoted them or finished cleaning them up.
@MainActor
final class DeviceSwitchCoordinator {
    private var revision: UInt64 = 0
    private var active: (target: [String]?, task: Task<Void, Error>, cancellable: Bool)?

    var isBusy: Bool { active != nil }

    /// A source refresh (nil target) follows the route. It must not supersede a user choice.
    func run(to target: [String]?, _ operation: @escaping @MainActor () async throws -> Void) async throws {
        // Even a request for the running target supersedes an older waiter.
        if target != nil { revision &+= 1 }
        let request = revision
        while let previous = active {
            if let target, previous.cancellable, previous.target != target {
                previous.task.cancel()
            }
            // Cancellation is cooperative. A cancelled fade may still own the secondary tap,
            // or may already have promoted it. Recheck the actual destination after it ends.
            _ = await previous.task.result
            guard request == revision else { return }
        }

        let task = Task { @MainActor in
            defer { self.active = nil }
            try Task.checkCancellation()
            try await operation()
        }
        active = (target, task, true)
        do {
            try await task.value
        } catch is CancellationError where task.isCancelled {
            return
        }
    }

    /// A newer choice can interrupt a fade, but must wait for an aggregate rebuild.
    func beginRebuild() throws {
        try Task.checkCancellation()
        active?.cancellable = false
    }

    func invalidate() {
        revision &+= 1
        active?.task.cancel()
    }
}
