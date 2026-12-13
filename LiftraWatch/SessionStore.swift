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

    /// 問い合わせの返事と applicationContext は届く順番が保証されないため、新しい方だけを残す。
    func apply(_ received: WatchSnapshot) {
        if let snapshot, snapshot.sentAt > received.sentAt { return }
        snapshot = received
    }
}
