struct UndoLastSetUseCase: Sendable {
    private let sets: any WorkoutSetRepository

    init(sets: any WorkoutSetRepository) {
        self.sets = sets
    }

    func execute() async throws -> WorkoutSet {
        guard let removed = try await sets.deleteLatest() else { throw WorkoutError.noPreviousSet }
        return removed
    }
}
