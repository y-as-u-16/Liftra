import Foundation
import Observation

/// 画面に出す最新のスナップショットを持つ。
@MainActor
@Observable
final class SessionStore {
    private(set) var snapshot: WatchSnapshot?
    private let connector = PhoneConnector()

    func start() {
        connector.start { [weak self] snapshot in
            Task { @MainActor in self?.apply(snapshot) }
        }
    }

    func refresh() {
        connector.requestSnapshot()
    }

    func apply(_ received: WatchSnapshot) {
        if let snapshot, received.isOlder(than: snapshot) { return }
        snapshot = received
    }
}
