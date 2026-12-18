import Foundation

/// 実施中トレーニングの「今の種目」に、重量と回数だけで記録する。
/// Siri が1回の発話で種目・重量・回数を取りきれない場合の代替手段（設計書 4.6）。
struct LogCurrentExerciseSetUseCase: Sendable {
    private let workouts: any WorkoutRepository
    private let restTimer: RestTimerSetting
    private let now: @Sendable () -> Date

    init(workouts: any WorkoutRepository, restTimer: RestTimerSetting = .alwaysOn, now: @escaping @Sendable () -> Date = Date.init) {
        self.workouts = workouts
        self.restTimer = restTimer
        self.now = now
    }

    func execute(input: SetInput) async throws -> LoggedSet {
        let date = now()
        let startsRest = await restTimer.isEnabled()
        return try await workouts.updateActive { active in
            guard let active else { throw WorkoutError.noCurrentExercise }
            let (updated, logged) = try active.loggingSetForActiveExercise(input, at: date)
            return (startsRest ? updated : updated.droppingRest(startedAt: date), logged)
        }
    }

    /// 操作した人が見ていた種目に記録する。遅れて届いても、もう一度届いても、操作した時刻の1セットになる。
    func execute(input: SetInput, target: ExerciseTarget, operation: RemoteOperation) async throws -> LoggedSet {
        let startsRest = await restTimer.isEnabled()
        return try await workouts.update(for: operation) { workout in
            // 保存した直後にアプリが止まると、同じ操作がもう一度届く。
            if let recorded = workout.completedSet(recordedAt: operation.issuedAt, source: input.source) {
                return (workout, recorded)
            }
            let (logged, set) = try workout.loggingSet(input, to: target, at: operation.issuedAt)
            let updated = startsRest ? logged : logged.droppingRest(startedAt: operation.issuedAt)
            return (updated.keepingProgress(of: workout, madeAfter: operation.issuedAt), set)
        }
    }
}
