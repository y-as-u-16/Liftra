import Foundation
import OSLog
import Synchronization

/// Watch に送る表示内容を、保存済みのトレーニングから読み出して組み立てる。
/// WatchConnectivity を使わずにテストできるよう、送受信（WatchConnectivityBridge）から分けている。
final class WatchSnapshotProvider: Sendable {
    private let activeWorkout: @Sendable () async throws -> Workout?
    private let previousRecord: @Sendable (UUID) async throws -> PreviousRecord?
    private let recentReceipts: @Sendable () -> [WatchReceipt]
    private let now: @Sendable () -> Date
    private let previousRecords = Mutex(PreviousRecordCache())

    init(
        activeWorkout: @escaping @Sendable () async throws -> Workout?,
        previousRecord: @escaping @Sendable (UUID) async throws -> PreviousRecord?,
        recentReceipts: @escaping @Sendable () -> [WatchReceipt] = { [] },
        now: @escaping @Sendable () -> Date
    ) {
        self.activeWorkout = activeWorkout
        self.previousRecord = previousRecord
        self.recentReceipts = recentReceipts
        self.now = now
    }

    convenience init(
        getActiveWorkout: GetActiveWorkoutUseCase,
        getPreviousRecord: GetPreviousRecordUseCase,
        ledger: WatchCommandLedger,
        now: @escaping @Sendable () -> Date
    ) {
        self.init(
            activeWorkout: { try await getActiveWorkout.execute() },
            previousRecord: { try await getPreviousRecord.execute(exerciseID: $0) },
            recentReceipts: { ledger.recent },
            now: now
        )
    }

    /// - Parameter receipts: 最近の分に加えて必ず載せる受領。Watch が今送った命令の結果に使う。
    func snapshot(for workout: Workout?, receipts: [WatchReceipt] = []) async -> WatchSnapshot {
        let previous = await previousRecords(for: workout)
        let included = Set(receipts.map(\.commandID))
        return WatchSnapshotBuilder.snapshot(
            for: workout,
            previous: previous,
            receipts: receipts + recentReceipts().filter { !included.contains($0.commandID) },
            now: now()
        )
    }

    /// 保存のたびに履歴を探すと記録の反映が遅れる。トレーニング中に前回の記録は変わらないため、種目ごとに一度だけ読む。
    /// 読むのは次の種目だけにする。後の種目の前回値は、その種目に進んだときに揃う。
    private func previousRecords(for workout: Workout?) async -> [UUID: PreviousRecord] {
        guard let workout, workout.isInProgress else {
            previousRecords.withLock { $0 = PreviousRecordCache() }
            return [:]
        }
        if let exerciseID = WatchSnapshotBuilder.nextExercise(of: workout)?.exerciseID,
           previousRecords.withLock({ $0.lookup(workoutID: workout.id, exerciseID: exerciseID) }) == nil {
            do {
                let record = try await previousRecord(exerciseID)
                previousRecords.withLock { $0.store(record, workoutID: workout.id, exerciseID: exerciseID) }
            } catch {
                // 前回値が読めなくても、今のトレーニングの表示は送る。覚えずに次の保存で読み直す。
                Logger.watch.error("Failed to read the previous record for Watch: \(error.localizedDescription, privacy: .public)")
            }
        }
        return previousRecords.withLock { $0.records(workoutID: workout.id) }
    }

    /// 読み込みに失敗したら nil。「実施していない」と送ると、Watch が誤って開始前の表示に戻るため。
    func current(receipts: [WatchReceipt] = []) async -> WatchSnapshot? {
        let workout: Workout?
        do {
            workout = try await activeWorkout()
        } catch {
            Logger.watch.error("Failed to read the active workout for Watch: \(error.localizedDescription, privacy: .public)")
            return nil
        }
        return await snapshot(for: workout, receipts: receipts)
    }
}

/// 実施中のトレーニング1回分の、種目ごとの前回の記録。
private struct PreviousRecordCache {
    private var workoutID: UUID?
    private var records: [UUID: PreviousRecord?] = [:]

    /// 外側の nil は「まだ読んでいない」、内側の nil は「前回の記録が無い」。
    func lookup(workoutID: UUID, exerciseID: UUID) -> PreviousRecord?? {
        guard self.workoutID == workoutID else { return nil }
        return records[exerciseID]
    }

    func records(workoutID: UUID) -> [UUID: PreviousRecord] {
        guard self.workoutID == workoutID else { return [:] }
        return records.compactMapValues { $0 }
    }

    mutating func store(_ record: PreviousRecord?, workoutID: UUID, exerciseID: UUID) {
        if self.workoutID != workoutID {
            self.workoutID = workoutID
            records = [:]
        }
        records[exerciseID] = .some(record)
    }
}

extension Logger {
    static let watch = Logger(subsystem: "com.egi-engineer.Liftra", category: "Watch")
}
