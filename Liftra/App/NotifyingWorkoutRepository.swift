import Foundation

/// 実施中トレーニングへの書き込みのあとに、最新の値を通知する Repository のデコレーター。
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

    func updateActive<Result: Sendable>(
        _ transform: @Sendable (Workout?) throws -> (Workout, Result)
    ) async throws -> Result {
        let result = try await inner.updateActive(transform)
        // 終了で実施中が無くなった場合も nil として伝え、通知や Live Activity を片付けさせる。
        await onActiveWorkoutChanged(try? await inner.active())
        return result
    }
}
