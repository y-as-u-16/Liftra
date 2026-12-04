import Foundation

struct LogSetUseCase: Sendable {
    private let workouts: any WorkoutRepository
    private let exercises: any ExerciseRepository
    private let defaultWorkoutName: String
    private let languageCode: String
    private let restTimer: RestTimerSetting
    private let now: @Sendable () -> Date

    init(
        workouts: any WorkoutRepository,
        exercises: any ExerciseRepository,
        defaultWorkoutName: String,
        languageCode: String,
        restTimer: RestTimerSetting = .alwaysOn,
        now: @escaping @Sendable () -> Date = Date.init
    ) {
        self.workouts = workouts
        self.exercises = exercises
        self.defaultWorkoutName = defaultWorkoutName
        self.languageCode = languageCode
        self.restTimer = restTimer
        self.now = now
    }

    /// 実施中のトレーニングが無ければ自動で開始してから記録する。
    /// ハンズフリーで使う場面で「開始しますか？」を挟むと手が止まるため（docs/DEVELOPMENT.md）。
    func execute(exerciseID: UUID, input: SetInput) async throws -> LoggedSet {
        let input = try input.validated()
        guard let exercise = try await exercises.find(id: exerciseID) else {
            throw WorkoutError.exerciseNotFound
        }
        let (name, languageCode, date) = (defaultWorkoutName, self.languageCode, now())
        let startsRest = await restTimer.isEnabled()
        return try await workouts.updateActive { active in
            let workout = active ?? Workout.start(name: name, at: date)
            let (updated, logged) = try workout.loggingSet(input, for: exercise, languageCode: languageCode, at: date)
            return (startsRest ? updated : updated.droppingRest(startedAt: date), logged)
        }
    }
}
