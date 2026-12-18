import Foundation
import OSLog
import Synchronization
import WatchConnectivity

/// Watch アプリとの窓口（docs/watch.md 2章）。保存のたびに最新の表示内容を送り、Watch からの問い合わせと命令に答える。
/// UseCase が揃う前に保存後の副作用へ渡す必要があるため、作ってから `start` で処理の中身を受け取る。
final class WatchConnectivityBridge: NSObject, WCSessionDelegate, Sendable {
    private struct Handlers {
        let provider: WatchSnapshotProvider
        let processor: WatchCommandProcessor
    }

    private let handlers = Mutex<Handlers?>(nil)

    func start(provider: WatchSnapshotProvider, processor: WatchCommandProcessor) {
        handlers.withLock { $0 = Handlers(provider: provider, processor: processor) }
        guard WCSession.isSupported() else { return }
        WCSession.default.delegate = self
        WCSession.default.activate()
    }

    /// `updateApplicationContext` は最新の1件だけを保持するため、Watch が離れていても古い値は溜まらない。
    func publish(_ workout: Workout?) async {
        guard let handlers = handlers.withLock({ $0 }), Self.canReachWatchApp else { return }
        // Watch の命令の途中で送ると、受領の無いスナップショットが先に届き、記録が二重に見える。終わってからまとめて送る。
        guard !handlers.processor.isRunning else { return }
        send(await handlers.provider.snapshot(for: workout))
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
              let snapshot = await handlers.withLock({ $0 })?.provider.current() else { return }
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
        guard let handlers = handlers.withLock({ $0 }), let request = WatchSyncPayload.request(from: message) else {
            reply.send([:])
            return
        }
        // 届いた順を保つため、Task に入る前に列に並べる。
        let processing = request.commands.map(handlers.processor.enqueue)
        Task {
            let receipts = await processing?.value ?? []
            guard let snapshot = await handlers.provider.current(receipts: receipts),
                  let dictionary = try? WatchSyncPayload.dictionary(for: snapshot) else {
                reply.send([:])
                return
            }
            reply.send(dictionary)
            // 返事が届かなかったときのために、同じ内容を後から届く経路にも載せる。
            if processing != nil, Self.canReachWatchApp { send(snapshot) }
        }
    }

    /// 圏外のときに預けられた命令。
    func session(_ session: WCSession, didReceiveUserInfo userInfo: [String: Any] = [:]) {
        guard let handlers = handlers.withLock({ $0 }),
              let commands = WatchSyncPayload.request(from: userInfo)?.commands else { return }
        let processing = handlers.processor.enqueue(commands)
        Task {
            _ = await processing.value
            await publishCurrent()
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
