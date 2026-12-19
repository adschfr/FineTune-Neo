// FineTune/Audio/Engine/DeviceSwitchCoordinator.swift

/// Serializes changes to one tap. The running task owns the secondary resources
/// until it has either promoted them or finished cleaning them up.
@MainActor
final class DeviceSwitchCoordinator {
    private var revision: UInt64 = 0
    private var generation: UInt64 = 0
    private final class Slot { var task: Task<Void, Error>? }
    private var tail: Task<Void, Error>?
    private var running: (target: [String]?, task: Task<Void, Error>, cancellable: Bool)?

    var isBusy: Bool { tail != nil }

    func run(to target: [String]?, _ operation: @escaping @MainActor () async throws -> Void) async throws {
        if let target {
            revision &+= 1
            if let running, running.cancellable, running.target != target {
                running.task.cancel()
            }
        }
        try await enqueue(target: target, revision: revision, operation)
    }

    /// A format rebuild must finish even if another output is requested.
    func rebuild(_ operation: @escaping @MainActor () async throws -> Void) async throws {
        try await enqueue(target: nil, revision: nil, operation)
    }

    private func enqueue(target: [String]?, revision request: UInt64?,
                         _ operation: @escaping @MainActor () async throws -> Void) async throws {
        // Register each waiter before yielding so a refresh cannot overtake a queued move.
        let previous = tail
        let slot = Slot()
        let lifetime = generation
        let task = Task { @MainActor in
            _ = await previous?.result
            guard lifetime == self.generation, request == nil || request == self.revision else { return }
            guard let current = slot.task else { return }
            self.running = (target, current, request != nil)
            defer { self.running = nil }
            try await operation()
        }
        tail = task
        slot.task = task
        defer {
            slot.task = nil
            if tail == task { tail = nil }
        }
        do {
            try await task.value
        } catch is CancellationError where task.isCancelled {
            return
        }
    }

    /// A newer choice can interrupt a fade, but must wait for an aggregate rebuild.
    func beginRebuild() throws {
        try Task.checkCancellation()
        running?.cancellable = false
    }

    func invalidate() {
        revision &+= 1
        generation &+= 1
        running?.task.cancel()
    }
}
