import Foundation
import Observation
import OSLog
import WatchKit

/// 画面に出す最新のスナップショットと、iPhone の受領を待つ命令を持つ。
@MainActor
@Observable
final class SessionStore {
    /// 続けて触れて2セット記録しないよう、操作の後に受け付けない時間。
    private static let tapCooldown: Duration = .seconds(1)
    private static let queueKey = "pendingCommands"

    private(set) var failure: String?
    private var snapshot: WatchSnapshot?
    private var queue = SessionStore.loadQueue()
    private var isSending = false
    private var isCoolingDown = false
    private let connector = PhoneConnector()

    /// iPhone の最新の値に、まだ反映されていない操作を重ねたもの。
    var session: WatchSnapshot.Session? {
        snapshot?.session?.applying(queue.commands)
    }

    var isBusy: Bool { isSending || isCoolingDown }

    /// 「iPhone に未反映 n 件」。送っている最中の命令は、まだ遅れていないので数えない。
    var pendingCount: Int {
        isSending ? queue.entries.count { $0.isHandedOver } : queue.entries.count
    }

    func start() {
        connector.start(PhoneConnector.Handlers(
            onSnapshot: { [weak self] snapshot in
                Task { @MainActor in self?.apply(snapshot) }
            },
            onReady: { [weak self] in
                Task { @MainActor in await self?.sync() }
            }
        ))
    }

    func perform(_ action: WatchCommand.Action) {
        guard !isBusy, let workoutID = snapshot?.session?.workoutID else { return }
        save(queue.appending(WatchCommand(id: UUID(), issuedAt: Date(), workoutID: workoutID, action: action)))
        WKInterfaceDevice.current().play(.success)
        isCoolingDown = true
        Task {
            try? await Task.sleep(for: Self.tapCooldown)
            isCoolingDown = false
        }
        Task { await sync() }
    }

    func dismissFailure() {
        failure = nil
    }

    /// 溜まっている命令を先頭から送る。無ければ最新の値だけを取りに行く。
    func sync() async {
        guard !isSending else { return }
        // 値を取りに行く間も記録できるよう、命令を送るときだけ操作を止める。
        guard !queue.entries.isEmpty else {
            if let snapshot = await connector.send(.snapshot) { apply(snapshot) }
            return
        }
        isSending = true
        defer { isSending = false }

        var batch = queue.batch
        while !batch.isEmpty, let reply = await connector.send(.run(batch)) {
            apply(reply)
            // 1件も進まなければ iPhone が保存に失敗している。続けて送らず、預けて次の機会を待つ。
            guard queue.batch != batch else { break }
            batch = queue.batch
        }
        handOverRemaining()
    }

    private func handOverRemaining() {
        let handedOver = queue.waitingForHandOver.prefix { connector.handOver($0) }.map(\.id)
        guard !handedOver.isEmpty else { return }
        save(queue.markingHandedOver(Set(handedOver)))
    }

    private func apply(_ received: WatchSnapshot) {
        let resolved = queue.resolving(received.receipts)
        if !resolved.resolvedIDs.isEmpty {
            save(resolved.queue)
            connector.cancelHandOver(of: resolved.resolvedIDs)
        }
        if !resolved.failures.isEmpty {
            failure = ([failure].compactMap { $0 } + resolved.failures).joined(separator: "\n\n")
            WKInterfaceDevice.current().play(.failure)
        }
        if let snapshot, received.isOlder(than: snapshot) { return }
        snapshot = received
    }

    // MARK: - 保存

    /// Watch アプリが終了しても未反映の件数と順番を失わないよう、変わるたびに保存する。
    private func save(_ queue: WatchCommandQueue) {
        self.queue = queue
        do {
            UserDefaults.standard.set(try JSONEncoder().encode(queue), forKey: Self.queueKey)
        } catch {
            Logger.phone.error("Failed to save pending commands: \(error.localizedDescription, privacy: .public)")
        }
    }

    private static func loadQueue() -> WatchCommandQueue {
        guard let data = UserDefaults.standard.data(forKey: queueKey) else { return WatchCommandQueue() }
        do {
            return try JSONDecoder().decode(WatchCommandQueue.self, from: data)
        } catch {
            Logger.phone.error("Failed to read pending commands: \(error.localizedDescription, privacy: .public)")
            return WatchCommandQueue()
        }
    }
}
