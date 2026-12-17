import Foundation
import OSLog
import Synchronization

/// Watch から届いた命令を、届いた順に1件ずつ、1回だけ実行する。
/// 即時の送信と圏外用の預かりで同じ命令が同時に届いても、二重に記録しない（docs/watch.md 6章）。
final class WatchCommandProcessor: Sendable {
    private let ledger: WatchCommandLedger
    private let execute: @Sendable (WatchCommand) async throws -> Void
    private let queue = Mutex(Queue())

    private struct Queue {
        var tail: Task<Void, Never>?
        var runningCount = 0
    }

    init(ledger: WatchCommandLedger, execute: @escaping @Sendable (WatchCommand) async throws -> Void) {
        self.ledger = ledger
        self.execute = execute
    }

    var isRunning: Bool {
        queue.withLock { $0.runningCount > 0 }
    }

    /// 列に並べるところまでを同期で行う。受信のたびに Task の中で並べると、届いた順が入れ替わるため。
    /// - Returns: 処理を終えた命令の受領。保存に失敗した命令と、その後ろの命令は含まない。
    func enqueue(_ commands: [WatchCommand]) -> Task<[WatchReceipt], Never> {
        queue.withLock { queue in
            let previous = queue.tail
            let task = Task {
                await previous?.value
                let receipts = await run(commands)
                self.queue.withLock { $0.runningCount -= 1 }
                return receipts
            }
            queue.runningCount += 1
            queue.tail = Task { _ = await task.value }
            return task
        }
    }

    private func run(_ commands: [WatchCommand]) async -> [WatchReceipt] {
        var receipts: [WatchReceipt] = []
        for command in commands {
            // 保存できなかった命令を飛ばして先に進むと順番が入れ替わる。受領を返さず、Watch からの再送に任せる。
            guard let receipt = await process(command) else { break }
            receipts.append(receipt)
        }
        return receipts
    }

    private func process(_ command: WatchCommand) async -> WatchReceipt? {
        if let receipt = ledger.receipt(for: command.id) { return receipt }
        let receipt: WatchReceipt
        do {
            try await execute(command)
            receipt = WatchReceipt(commandID: command.id, failure: nil)
        } catch let error as WorkoutError {
            receipt = WatchReceipt(commandID: command.id, failure: Self.failureText(for: command, error: error))
        } catch {
            Logger.watch.error("Failed to apply a Watch command: \(error.localizedDescription, privacy: .public)")
            return nil
        }
        ledger.record(receipt)
        return receipt
    }

    /// 遅れて分かった失敗でも、どの記録のことか分かるように中身を添える。
    private static func failureText(for command: WatchCommand, error: WorkoutError) -> String {
        let reason = String(localized: ErrorMessages.message(for: error))
        guard case .logSet(let exercise, _, let weightKg, let reps) = command.action else { return reason }
        return "\(exercise.name) \(String(localized: SetMessages.summary(weightKg: weightKg, reps: reps)))\n\(reason)"
    }
}
