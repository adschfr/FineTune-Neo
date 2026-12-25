import Foundation

@MainActor
protocol AudioProcessMonitoring: AnyObject {
    var activeApps: [AudioApp] { get }
    /// Available during the synchronous onAppsChanged callback. Nil outside it.
    var playingPIDsAtRefresh: Set<pid_t>? { get }
    var onAppsChanged: (([AudioApp]) -> Void)? { get set }

    func start()
    func stop()
}
