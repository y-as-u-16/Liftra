import Foundation
import OSLog

/// Watch に送る表示内容を、保存済みのトレーニングから読み出して組み立てる。
/// WatchConnectivity を使わずにテストできるよう、送受信（WatchConnectivityBridge）から分けている。
final class WatchSnapshotProvider: Sendable {
    private let activeWorkout: @Sendable () async throws -> Workout?
    private let previousRecord: @Sendable (UUID) async throws -> PreviousRecord?
    private let now: @Sendable () -> Date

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
        var previous: PreviousRecord?
        if let exercise = workout.flatMap(WatchSnapshotBuilder.nextExercise) {
            // 前回値が読めなくても、今のトレーニングの表示は送る。
            previous = try? await previousRecord(exercise.exerciseID)
        }
        return WatchSnapshotBuilder.snapshot(for: workout, previous: previous, now: now())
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

extension Logger {
    static let watch = Logger(subsystem: "com.egi-engineer.Liftra", category: "Watch")
}
