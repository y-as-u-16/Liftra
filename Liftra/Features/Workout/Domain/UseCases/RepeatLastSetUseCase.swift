import Foundation

struct RepeatLastSetUseCase: Sendable {
    private let workouts: any WorkoutRepository
    private let defaultWorkoutName: String
    private let restTimer: RestTimerSetting
    private let now: @Sendable () -> Date

    init(
        workouts: any WorkoutRepository,
        defaultWorkoutName: String,
        restTimer: RestTimerSetting = .alwaysOn,
        now: @escaping @Sendable () -> Date = Date.init
    ) {
        self.workouts = workouts
        self.defaultWorkoutName = defaultWorkoutName
        self.restTimer = restTimer
        self.now = now
    }

    /// 実施中トレーニングの直前のセットを繰り返す。実施中にまだセットが無ければ、
    /// 前回のトレーニングの最後のセットから始める。
    func execute(source: RecordSource) async throws -> LoggedSet {
        // 完了済みのトレーニングは書き換わらないため、1操作の外で読んでも食い違わない。
        let previous = try await workouts.recentCompleted(limit: 1).first?.lastCompletedSet
        let (name, date) = (defaultWorkoutName, now())
        let startsRest = await restTimer.isEnabled()

        return try await workouts.updateActive { active in
            let (updated, logged) = try Self.repeating(active: active, previous: previous, name: name, source: source, at: date)
            return (startsRest ? updated : updated.droppingRest(startedAt: date), logged)
        }
    }

    private static func repeating(
        active: Workout?,
        previous: LoggedSet?,
        name: String,
        source: RecordSource,
        at date: Date
    ) throws -> (Workout, LoggedSet) {
        if let active, let last = active.lastCompletedSet {
            return try active.repeating(last, source: source, at: date)
        }
        guard let previous else { throw WorkoutError.noPreviousSet }
        let workout = active ?? Workout.start(name: name, at: date)
        return try workout.repeating(previous, source: source, at: date)
    }
}
