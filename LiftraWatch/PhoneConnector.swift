import Foundation
import OSLog
import Synchronization
import WatchConnectivity

/// iPhone との送受信（docs/watch.md 2章）。受け取ったスナップショットを `onSnapshot` で渡す。
/// 正本は iPhone にあるため、Watch は届いた値で表示を上書きするだけにする。
final class PhoneConnector: NSObject, WCSessionDelegate, Sendable {
    struct Handlers: Sendable {
        let onSnapshot: @Sendable (WatchSnapshot) -> Void
        /// iPhone とつながり、溜めた命令を送れるようになった。
        let onReady: @Sendable () -> Void
    }

    /// 返事を待つ上限。超えたら OS に預けて次の操作に進めるようにする。二重に届いても iPhone が弾く。
    private static let replyTimeout: Duration = .seconds(5)

    private let handlers = Mutex<Handlers?>(nil)

    func start(_ handlers: Handlers) {
        self.handlers.withLock { $0 = handlers }
        guard WCSession.isSupported() else { return }
        WCSession.default.delegate = self
        WCSession.default.activate()
    }

    /// 今すぐ iPhone に依頼し、返事のスナップショットを返す。届かない・返事が無いときは nil。
    func send(_ request: WatchRequest) async -> WatchSnapshot? {
        let session = WCSession.default
        guard session.activationState == .activated, session.isReachable else { return nil }
        let message: [String: Any]
        do {
            message = try WatchSyncPayload.dictionary(for: request)
        } catch {
            Logger.phone.error("Failed to encode a request: \(error.localizedDescription, privacy: .public)")
            return nil
        }
        return await withCheckedContinuation { continuation in
            let reply = FirstReply(continuation)
            session.sendMessage(
                message,
                replyHandler: { [weak self] dictionary in
                    let snapshot = WatchSyncPayload.snapshot(from: dictionary)
                    if !reply.resume(with: snapshot), let snapshot {
                        // 待つのをやめた後に届いた返事。受領は捨てずに反映する。
                        self?.deliver(snapshot)
                    }
                },
                errorHandler: { error in
                    Logger.phone.error("Request failed: \(error.localizedDescription, privacy: .public)")
                    _ = reply.resume(with: nil)
                }
            )
            Task {
                try? await Task.sleep(for: Self.replyTimeout)
                _ = reply.resume(with: nil)
            }
        }
    }

    /// 届くまで OS に預ける。前に預けた分は、新しい分に含まれているので取り下げる。Watch アプリを閉じても、つながったときに届く。
    /// - Returns: 預けられたら true。
    func handOver(_ commands: [WatchCommand]) -> Bool {
        let session = WCSession.default
        guard session.activationState == .activated else { return false }
        do {
            let superseded = session.outstandingUserInfoTransfers
            session.transferUserInfo(try WatchSyncPayload.dictionary(for: .run(commands)))
            superseded.forEach { $0.cancel() }
            return true
        } catch {
            Logger.phone.error("Failed to encode commands: \(error.localizedDescription, privacy: .public)")
            return false
        }
    }

    /// 即時の送信で処理が済んだ命令を、預けた分から取り下げる。
    func cancelHandOver(of ids: Set<UUID>) {
        guard !ids.isEmpty, WCSession.default.activationState == .activated else { return }
        for transfer in WCSession.default.outstandingUserInfoTransfers {
            let commands = WatchSyncPayload.request(from: transfer.userInfo)?.commands ?? []
            if !commands.isEmpty, commands.allSatisfy({ ids.contains($0.id) }) {
                transfer.cancel()
            }
        }
    }

    private func deliver(_ snapshot: WatchSnapshot) {
        handlers.withLock { $0 }?.onSnapshot(snapshot)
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
        handlers.withLock { $0 }?.onReady()
    }

    func session(_ session: WCSession, didReceiveApplicationContext applicationContext: [String: Any]) {
        guard let snapshot = WatchSyncPayload.snapshot(from: applicationContext) else { return }
        deliver(snapshot)
    }

    func sessionReachabilityDidChange(_ session: WCSession) {
        if session.isReachable {
            handlers.withLock { $0 }?.onReady()
        }
    }
}

/// 返事・失敗・時間切れのうち、最初の1つだけで待ちを解く。
private final class FirstReply: Sendable {
    private let continuation: Mutex<CheckedContinuation<WatchSnapshot?, Never>?>

    init(_ continuation: CheckedContinuation<WatchSnapshot?, Never>) {
        self.continuation = Mutex(continuation)
    }

    /// - Returns: すでに待ちを解いていたら false。
    func resume(with snapshot: WatchSnapshot?) -> Bool {
        let waiting = continuation.withLock { current in
            defer { current = nil }
            return current
        }
        waiting?.resume(returning: snapshot)
        return waiting != nil
    }
}

extension Logger {
    static let phone = Logger(subsystem: "com.egi-engineer.Liftra.watchkitapp", category: "Phone")
}
