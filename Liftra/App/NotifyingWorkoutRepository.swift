import Foundation
import Synchronization

/// 実施中トレーニングへの書き込みのあとに、保存した値を通知する Repository のデコレーター。
/// 休憩の通知や Live Activity を、Siri・画面・ロック画面のどこから変えても同じ値に合わせるため（docs/DEVELOPMENT.md Phase 3）。
struct NotifyingWorkoutRepository: WorkoutRepository {
    private let inner: any WorkoutRepository
    private let onActiveWorkoutChanged: @Sendable (Workout?) async -> Void

    init(inner: any WorkoutRepository, onActiveWorkoutChanged: @escaping @Sendable (Workout?) async -> Void) {
        self.inner = inner
        self.onActiveWorkoutChanged = onActiveWorkoutChanged
    }

    func active() async throws -> Workout? {
        try await inner.active()
    }

    func recentCompleted(limit: Int) async throws -> [Workout] {
        try await inner.recentCompleted(limit: limit)
    }

    func completed(since date: Date) async throws -> [Workout] {
        try await inner.completed(since: date)
    }

    func latestCompleted(containing exerciseID: UUID) async throws -> Workout? {
        try await inner.latestCompleted(containing: exerciseID)
    }

    func completed(in interval: DateInterval) async throws -> [Workout] {
        try await inner.completed(in: interval)
    }

    func workout(id: UUID) async throws -> Workout? {
        try await inner.workout(id: id)
    }

    // 完了済みの修正・削除は実施中のトレーニングに影響しないので、通知しない。
    func updateCompleted(id: UUID, _ transform: @Sendable (Workout) throws -> Workout) async throws -> Bool {
        try await inner.updateCompleted(id: id, transform)
    }

    func deleteCompleted(id: UUID) async throws -> Bool {
        try await inner.deleteCompleted(id: id)
    }

    func resumeCompleted(id: UUID, _ transform: @Sendable (Workout) throws -> Workout) async throws -> Workout {
        let workout = try await inner.resumeCompleted(id: id, transform)
        await onActiveWorkoutChanged(workout)
        return workout
    }

    func updateActive<Result: Sendable>(
        _ transform: @Sendable (Workout?) throws -> (Workout, Result)
    ) async throws -> Result {
        // 保存した値そのものを通知する。保存後に読み直すと、読み直しの失敗で休憩を誤って
        // 取り消したり、同時の書き込みで古い値が最後に届いたりするため。
        let saved = Mutex<Workout?>(nil)
        let result = try await inner.updateActive { current in
            let (updated, result) = try transform(current)
            saved.withLock { $0 = updated }
            return (updated, result)
        }
        let workout = saved.withLock { $0 }
        // 終了したトレーニングは「実施中なし」として伝え、通知や Live Activity を片付けさせる。
        await onActiveWorkoutChanged(workout?.isInProgress == true ? workout : nil)
        return result
    }
}
