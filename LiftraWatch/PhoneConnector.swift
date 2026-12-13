import Foundation
import OSLog
import Synchronization
import WatchConnectivity

/// iPhone との送受信（docs/watch.md 2章）。受け取ったスナップショットを `onSnapshot` で渡す。
/// 正本は iPhone にあるため、Watch は届いた値で表示を上書きするだけにする。
final class PhoneConnector: NSObject, WCSessionDelegate, Sendable {
    private let onSnapshot = Mutex<(@Sendable (WatchSnapshot) -> Void)?>(nil)

    func start(onSnapshot: @escaping @Sendable (WatchSnapshot) -> Void) {
        self.onSnapshot.withLock { $0 = onSnapshot }
        guard WCSession.isSupported() else { return }
        WCSession.default.delegate = self
        WCSession.default.activate()
    }

    /// iPhone が近くにあれば最新の値を問い合わせる。届かなければ、前に受け取った値のまま表示する。
    func requestSnapshot() {
        let session = WCSession.default
        guard session.activationState == .activated, session.isReachable,
              let message = try? WatchSyncPayload.dictionary(for: .snapshot) else { return }
        session.sendMessage(
            message,
            replyHandler: { [weak self] reply in
                guard let snapshot = WatchSyncPayload.snapshot(from: reply) else { return }
                self?.deliver(snapshot)
            },
            errorHandler: { error in
                Logger.phone.error("Snapshot request failed: \(error.localizedDescription, privacy: .public)")
            }
        )
    }

    private func deliver(_ snapshot: WatchSnapshot) {
        onSnapshot.withLock { $0 }?(snapshot)
    }

    // MARK: - WCSessionDelegate

    func session(_ session: WCSession, activationDidCompleteWith state: WCSessionActivationState, error: Error?) {
        if let error {
            Logger.phone.error("WatchConnectivity activation failed: \(error.localizedDescription, privacy: .public)")
        }
        guard state == .activated else { return }
        // 前回までに届いた最新の値を先に出し、つながっていれば新しい値を取りに行く。
        if let snapshot = WatchSyncPayload.snapshot(from: session.receivedApplicationContext) {
            deliver(snapshot)
        }
        requestSnapshot()
    }

    func session(_ session: WCSession, didReceiveApplicationContext applicationContext: [String: Any]) {
        guard let snapshot = WatchSyncPayload.snapshot(from: applicationContext) else { return }
        deliver(snapshot)
    }

    func sessionReachabilityDidChange(_ session: WCSession) {
        if session.isReachable {
            requestSnapshot()
        }
    }
}

private extension Logger {
    static let phone = Logger(subsystem: "com.egi-engineer.Liftra.watchkitapp", category: "Phone")
}
