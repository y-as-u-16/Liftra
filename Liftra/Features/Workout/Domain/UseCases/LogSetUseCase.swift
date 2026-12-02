import Foundation

struct LogSetUseCase: Sendable {
    static let weightRange: ClosedRange<Double> = 0...1000
    static let repsRange: ClosedRange<Int> = 1...999

    private let sets: any WorkoutSetRepository
    private let exercises: any ExerciseRepository
    private let languageCode: String
    private let now: @Sendable () -> Date

    init(
        sets: any WorkoutSetRepository,
        exercises: any ExerciseRepository,
        languageCode: String,
        now: @escaping @Sendable () -> Date = Date.init
    ) {
        self.sets = sets
        self.exercises = exercises
        self.languageCode = languageCode
        self.now = now
    }

    func execute(exerciseID: UUID, weightKg: Double, reps: Int, source: RecordSource) async throws -> WorkoutSet {
        guard Self.weightRange.contains(weightKg) else { throw WorkoutError.invalidWeight }
        guard Self.repsRange.contains(reps) else { throw WorkoutError.invalidReps }
        guard let exercise = try await exercises.find(id: exerciseID) else {
            throw WorkoutError.exerciseNotFound
        }

        let set = WorkoutSet(
            id: UUID(),
            exerciseID: exercise.id,
            exerciseName: exercise.displayName(languageCode: languageCode),
            weightKg: weightKg,
            reps: reps,
            source: source,
            completedAt: now()
        )
        try await sets.save(set)
        return set
    }
}
