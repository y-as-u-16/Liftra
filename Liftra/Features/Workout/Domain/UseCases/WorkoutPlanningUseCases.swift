import Foundation

/// 記録画面の追加シートから種目を足す・入れ替える（Issue #80）。
struct PlanWorkoutExerciseUseCase: Sendable {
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

    /// - Parameter recentlyAdded: 今の種目の間に足した種目（`Workout.exerciseBeforeAddition`）。
    func add(exerciseID: UUID, recentlyAdded: Set<UUID> = []) async throws -> Workout {
        let (exercise, previous) = try await load(exerciseID)
        let (name, languageCode, date) = (defaultWorkoutName, self.languageCode, now())
        return try await workouts.updateActive { active in
            let workout = active ?? Workout.start(name: name, at: date)
            let updated = try workout.addingPlannedExercise(
                exercise, previous: previous, recentlyAdded: recentlyAdded, languageCode: languageCode
            )
            return (updated, updated)
        }
    }

    func replace(_ workoutExerciseID: UUID, with exerciseID: UUID) async throws -> Workout {
        let (exercise, previous) = try await load(exerciseID)
        let languageCode = self.languageCode
        return try await workouts.updateActive { active in
            guard let active else { throw WorkoutError.noActiveWorkout }
            let updated = try active.replacingExercise(workoutExerciseID, with: exercise, previous: previous, languageCode: languageCode)
            return (updated, updated)
        }
    }

    private func load(_ exerciseID: UUID) async throws -> (Exercise, PreviousRecord?) {
        guard let exercise = try await exercises.find(id: exerciseID) else {
            throw WorkoutError.exerciseNotFound
        }
        let previous = try await workouts.latestCompleted(containing: exerciseID)
            .flatMap { PreviousRecord(workout: $0, exerciseID: exerciseID) }
        return (exercise, previous)
    }
}
