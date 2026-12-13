import Foundation
import OSLog
import Synchronization

/// Watch に送る表示内容を、保存済みのトレーニングから読み出して組み立てる。
/// WatchConnectivity を使わずにテストできるよう、送受信（WatchConnectivityBridge）から分けている。
final class WatchSnapshotProvider: Sendable {
    private let activeWorkout: @Sendable () async throws -> Workout?
    private let previousRecord: @Sendable (UUID) async throws -> PreviousRecord?
    private let now: @Sendable () -> Date
    private let previousRecords = Mutex(PreviousRecordCache())

    init(
        activeWorkout: @escaping @Sendable () async throws -> Workout?,
        previousRecord: @escaping @Sendable (UUID) async throws -> PreviousRecord?,
        now: @escaping @Sendable () -> Date
    ) {
        self.activeWorkout = activeWorkout
        self.previousRecord = previousRecord
        self.now = now
    }

    convenience init(
        getActiveWorkout: GetActiveWorkoutUseCase,
        getPreviousRecord: GetPreviousRecordUseCase,
        now: @escaping @Sendable () -> Date
    ) {
        self.init(
            activeWorkout: { try await getActiveWorkout.execute() },
            previousRecord: { try await getPreviousRecord.execute(exerciseID: $0) },
            now: now
        )
    }

    func snapshot(for workout: Workout?) async -> WatchSnapshot {
        let previous = await previousRecord(for: workout)
        return WatchSnapshotBuilder.snapshot(for: workout, previous: previous, now: now())
    }

    /// 保存のたびに履歴を探すと記録の反映が遅れる。トレーニング中に前回の記録は変わらないため、種目ごとに一度だけ読む。
    private func previousRecord(for workout: Workout?) async -> PreviousRecord? {
        guard let workout, workout.isInProgress else {
            previousRecords.withLock { $0 = PreviousRecordCache() }
            return nil
        }
        guard let exerciseID = WatchSnapshotBuilder.nextExercise(of: workout)?.exerciseID else { return nil }
        if let cached = previousRecords.withLock({ $0.lookup(workoutID: workout.id, exerciseID: exerciseID) }) {
            return cached
        }
        do {
            let record = try await previousRecord(exerciseID)
            previousRecords.withLock { $0.store(record, workoutID: workout.id, exerciseID: exerciseID) }
            return record
        } catch {
            // 前回値が読めなくても、今のトレーニングの表示は送る。覚えずに次の保存で読み直す。
            return nil
        }
    }

    /// 読み込みに失敗したら nil。「実施していない」と送ると、Watch が誤って開始前の表示に戻るため。
    func current() async -> WatchSnapshot? {
        let workout: Workout?
        do {
            workout = try await activeWorkout()
        } catch {
            Logger.watch.error("Failed to read the active workout for Watch: \(error.localizedDescription, privacy: .public)")
            return nil
        }
        return await snapshot(for: workout)
    }

    /// Watch からの問い合わせへの返事。答えられない問い合わせには nil を返す。
    func reply(to request: WatchRequest?) async -> WatchSnapshot? {
        guard request == .snapshot else { return nil }
        return await current()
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
