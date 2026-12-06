import Foundation

/// トレーニングの開始・終了・種目の追加。いずれも実施中トレーニングを1操作で更新する。
struct StartWorkoutUseCase: Sendable {
    private let workouts: any WorkoutRepository
    private let defaultName: String
    private let now: @Sendable () -> Date

    init(workouts: any WorkoutRepository, defaultName: String, now: @escaping @Sendable () -> Date = Date.init) {
        self.workouts = workouts
        self.defaultName = defaultName
        self.now = now
    }

    func execute() async throws -> Workout {
        let name = defaultName
        let date = now()
        return try await workouts.updateActive { active in
            // 設計書 8.1。実施中があれば新しく始めず、そちらへ戻ってもらう。
            guard active == nil else { throw WorkoutError.workoutAlreadyInProgress }
            let started = Workout.start(name: name, at: date)
            return (started, started)
        }
    }
}

struct FinishWorkoutUseCase: Sendable {
    private let workouts: any WorkoutRepository
    private let now: @Sendable () -> Date
    private let onFinished: @Sendable (Workout) async -> Void

    init(
        workouts: any WorkoutRepository,
        now: @escaping @Sendable () -> Date = Date.init,
        onFinished: @escaping @Sendable (Workout) async -> Void = { _ in }
    ) {
        self.workouts = workouts
        self.now = now
        self.onFinished = onFinished
    }

    /// 終了の保存が済んでから onFinished を呼ぶ。ヘルスケアへの書き出しが失敗しても記録は残す。
    func execute() async throws -> Workout {
        let date = now()
        let finished = try await workouts.updateActive { active in
            guard let active else { throw WorkoutError.noActiveWorkout }
            let finished = try active.finished(at: date)
            return (finished, finished)
        }
        await onFinished(finished)
        return finished
    }
}

struct DiscardWorkoutUseCase: Sendable {
    private let workouts: any WorkoutRepository
    private let now: @Sendable () -> Date

    init(workouts: any WorkoutRepository, now: @escaping @Sendable () -> Date = Date.init) {
        self.workouts = workouts
        self.now = now
    }

    func execute() async throws {
        let date = now()
        try await workouts.updateActive { active in
            guard let active else { throw WorkoutError.noActiveWorkout }
            return (try active.discarded(at: date), ())
        }
    }
}

struct AddExerciseToWorkoutUseCase: Sendable {
    private let workouts: any WorkoutRepository
    private let exercises: any ExerciseRepository
    private let defaultWorkoutName: String
    private let languageCode: String
    private let now: @Sendable () -> Date

    init(
        workouts: any WorkoutRepository,
        exercises: any ExerciseRepository,
        defaultWorkoutName: String,
        languageCode: String,
        now: @escaping @Sendable () -> Date = Date.init
    ) {
        self.workouts = workouts
        self.exercises = exercises
        self.defaultWorkoutName = defaultWorkoutName
        self.languageCode = languageCode
        self.now = now
    }

    func execute(exerciseID: UUID) async throws -> Workout {
        guard let exercise = try await exercises.find(id: exerciseID) else {
            throw WorkoutError.exerciseNotFound
        }
        let (name, languageCode, date) = (defaultWorkoutName, self.languageCode, now())
        return try await workouts.updateActive { active in
            let workout = active ?? Workout.start(name: name, at: date)
            let (updated, _) = try workout.addingExercise(exercise, languageCode: languageCode)
            return (updated, updated)
        }
    }
}
