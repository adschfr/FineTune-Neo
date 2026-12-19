/// Re-read the current device state once after a burst of changes during a rebuild.
@MainActor
final class OutputFormatCoordinator {
    private var running: Set<String> = []
    private var pending: Set<String> = []
    private var releaseAfterRebuild: Set<String> = []

    func contains(_ uid: String) -> Bool { running.contains(uid) }

    func preparing(_ uid: String) {
        releaseAfterRebuild.remove(uid)
    }

    func unchanged(_ uid: String, release: () -> Void) {
        if running.contains(uid) {
            releaseAfterRebuild.insert(uid)
        } else {
            release()
        }
    }

    func run(_ uid: String, rebuild: () async -> Void, release: () -> Void) async {
        guard running.insert(uid).inserted else {
            pending.insert(uid)
            return
        }
        repeat {
            await rebuild()
        } while pending.remove(uid) != nil
        running.remove(uid)
        if releaseAfterRebuild.remove(uid) != nil { release() }
    }
}
