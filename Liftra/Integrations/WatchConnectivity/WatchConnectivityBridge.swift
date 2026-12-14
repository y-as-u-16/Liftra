import Foundation
import OSLog
import Synchronization
import WatchConnectivity

/// Watch アプリとの窓口（docs/watch.md 2章）。保存のたびに最新の表示内容を送り、Watch からの問い合わせに答える。
/// UseCase が揃う前に保存後の副作用へ渡す必要があるため、作ってから `start` で表示内容の作り手を受け取る。
final class WatchConnectivityBridge: NSObject, WCSessionDelegate, Sendable {
    private let provider = Mutex<WatchSnapshotProvider?>(nil)

    func start(_ provider: WatchSnapshotProvider) {
        self.provider.withLock { $0 = provider }
        guard WCSession.isSupported() else { return }
        WCSession.default.delegate = self
        WCSession.default.activate()
    }

    /// `updateApplicationContext` は最新の1件だけを保持するため、Watch が離れていても古い値は溜まらない。
    func publish(_ workout: Workout?) async {
        guard let provider = provider.withLock({ $0 }), Self.canReachWatchApp else { return }
        send(await provider.snapshot(for: workout))
    }

    private func send(_ snapshot: WatchSnapshot) {
        do {
            try WCSession.default.updateApplicationContext(WatchSyncPayload.dictionary(for: snapshot))
            Logger.watch.debug("Sent snapshot to Watch: active=\(snapshot.session != nil, privacy: .public)")
        } catch {
            Logger.watch.error("Failed to send snapshot to Watch: \(error.localizedDescription, privacy: .public)")
        }
    }

    private static var canReachWatchApp: Bool {
        guard WCSession.isSupported() else { return false }
        let session = WCSession.default
        return session.activationState == .activated && session.isPaired && session.isWatchAppInstalled
    }

    private func publishCurrent() async {
        guard Self.canReachWatchApp,
              let snapshot = await provider.withLock({ $0 })?.current() else { return }
        send(snapshot)
    }

    // MARK: - WCSessionDelegate

    func session(_ session: WCSession, activationDidCompleteWith state: WCSessionActivationState, error: Error?) {
        if let error {
            Logger.watch.error("WatchConnectivity activation failed: \(error.localizedDescription, privacy: .public)")
        }
        guard state == .activated else { return }
        Task { await publishCurrent() }
    }

    func sessionWatchStateDidChange(_ session: WCSession) {
        Task { await publishCurrent() }
    }

    func sessionDidBecomeInactive(_ session: WCSession) {}

    /// 別の Watch に切り替えると無効になる。新しい Watch とつなぎ直すため、もう一度有効にする。
    func sessionDidDeactivate(_ session: WCSession) {
        session.activate()
    }

    func session(
        _ session: WCSession,
        didReceiveMessage message: [String: Any],
        replyHandler: @escaping ([String: Any]) -> Void
    ) {
        let reply = ReplyHandler(replyHandler)
        let request = WatchSyncPayload.request(from: message)
        let provider = provider.withLock { $0 }
        Task {
            guard let snapshot = await provider?.reply(to: request),
                  let dictionary = try? WatchSyncPayload.dictionary(for: snapshot) else {
                reply.send([:])
                return
            }
            reply.send(dictionary)
        }
    }
}

/// WatchConnectivity の返事の関数は Sendable と宣言されていないが、どのスレッドから1回呼んでもよい。
private struct ReplyHandler: @unchecked Sendable {
    private let handler: ([String: Any]) -> Void

    init(_ handler: @escaping ([String: Any]) -> Void) {
        self.handler = handler
    }

    func send(_ dictionary: [String: Any]) {
        handler(dictionary)
    }
}
