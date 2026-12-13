import Foundation
import OSLog
import Synchronization
import WatchConnectivity

/// Watch アプリとの窓口（docs/watch.md 2章）。保存のたびに最新の表示内容を送り、Watch からの問い合わせに答える。
/// UseCase が揃う前に保存後の副作用へ渡す必要があるため、作ってから `start` で UseCase を受け取る。
final class WatchConnectivityBridge: NSObject, WCSessionDelegate, Sendable {
    struct Source: Sendable {
        let getActiveWorkout: GetActiveWorkoutUseCase
        let getPreviousRecord: GetPreviousRecordUseCase
        let now: @Sendable () -> Date
    }

    private let source = Mutex<Source?>(nil)

    func start(_ source: Source) {
        self.source.withLock { $0 = source }
        guard WCSession.isSupported() else { return }
        WCSession.default.delegate = self
        WCSession.default.activate()
    }

    /// `updateApplicationContext` は最新の1件だけを保持するため、Watch が離れていても古い値は溜まらない。
    func publish(_ workout: Workout?) async {
        guard let source = source.withLock({ $0 }), Self.canReachWatchApp else { return }
        send(await Self.snapshot(for: workout, source: source))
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

    private static func snapshot(for workout: Workout?, source: Source) async -> WatchSnapshot {
        var previous: PreviousRecord?
        if let exercise = workout.flatMap(WatchSnapshotBuilder.nextExercise) {
            // 前回値が読めなくても、今のトレーニングの表示は送る。
            previous = try? await source.getPreviousRecord.execute(exerciseID: exercise.exerciseID)
        }
        return WatchSnapshotBuilder.snapshot(for: workout, previous: previous, now: source.now())
    }

    /// 読み込みに失敗したら nil。「実施していない」と送ると、Watch が誤って開始前の表示に戻るため。
    private func currentSnapshot() async -> WatchSnapshot? {
        guard let source = source.withLock({ $0 }) else { return nil }
        do {
            let workout = try await source.getActiveWorkout.execute()
            return await Self.snapshot(for: workout, source: source)
        } catch {
            Logger.watch.error("Failed to read the active workout for Watch: \(error.localizedDescription, privacy: .public)")
            return nil
        }
    }

    private func publishCurrent() async {
        guard Self.canReachWatchApp, let snapshot = await currentSnapshot() else { return }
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
        guard WatchSyncPayload.request(from: message) == .snapshot else {
            reply.send([:])
            return
        }
        Task {
            guard let snapshot = await currentSnapshot(),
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

private extension Logger {
    static let watch = Logger(subsystem: "com.egi-engineer.Liftra", category: "Watch")
}
