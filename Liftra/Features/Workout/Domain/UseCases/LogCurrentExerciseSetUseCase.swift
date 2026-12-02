import Foundation

/// 実施中トレーニングの「今の種目」に、重量と回数だけで記録する。
/// Siri が1回の発話で種目・重量・回数を取りきれない場合の代替手段（設計書 4.6）。
struct LogCurrentExerciseSetUseCase: Sendable {
    private let workouts: any WorkoutRepository
    private let now: @Sendable () -> Date

    init(workouts: any WorkoutRepository, now: @escaping @Sendable () -> Date = Date.init) {
        self.workouts = workouts
        self.now = now
    }

    func execute(input: SetInput) async throws -> LoggedSet {
        let date = now()
        return try await workouts.updateActive { active in
            guard let active else { throw WorkoutError.noCurrentExercise }
            return try active.loggingSetForActiveExercise(input, at: date)
        }
    }
}
