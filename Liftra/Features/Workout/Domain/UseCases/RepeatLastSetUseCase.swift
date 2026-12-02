import Foundation

struct RepeatLastSetUseCase: Sendable {
    private let workouts: any WorkoutRepository
    private let defaultWorkoutName: String
    private let now: @Sendable () -> Date

    init(
        workouts: any WorkoutRepository,
        defaultWorkoutName: String,
        now: @escaping @Sendable () -> Date = Date.init
    ) {
        self.workouts = workouts
        self.defaultWorkoutName = defaultWorkoutName
        self.now = now
    }

    /// 実施中トレーニングの直前のセットを繰り返す。実施中にまだセットが無ければ、
    /// 前回のトレーニングの最後のセットから始める。
    func execute(source: RecordSource) async throws -> LoggedSet {
        // 完了済みのトレーニングは書き換わらないため、1操作の外で読んでも食い違わない。
        let previous = try await workouts.recentCompleted(limit: 1).first?.lastCompletedSet
        let (name, date) = (defaultWorkoutName, now())

        return try await workouts.updateActive { active in
            if let active, let last = active.lastCompletedSet {
                return try active.repeating(last, source: source, at: date)
            }
            guard let previous else { throw WorkoutError.noPreviousSet }
            let workout = active ?? Workout.start(name: name, at: date)
            return try workout.repeating(previous, source: source, at: date)
        }
    }
}
