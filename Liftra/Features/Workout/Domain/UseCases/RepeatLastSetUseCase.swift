import Foundation

struct RepeatLastSetUseCase: Sendable {
    private let sets: any WorkoutSetRepository
    private let now: @Sendable () -> Date

    init(sets: any WorkoutSetRepository, now: @escaping @Sendable () -> Date = Date.init) {
        self.sets = sets
        self.now = now
    }

    func execute(source: RecordSource) async throws -> WorkoutSet {
        guard let last = try await sets.latest() else { throw WorkoutError.noPreviousSet }

        let set = WorkoutSet(
            id: UUID(),
            exerciseID: last.exerciseID,
            exerciseName: last.exerciseName,
            weightKg: last.weightKg,
            reps: last.reps,
            source: source,
            completedAt: now()
        )
        try await sets.save(set)
        return set
    }
}
