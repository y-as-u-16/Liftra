struct GetRecentSetsUseCase: Sendable {
    private let sets: any WorkoutSetRepository

    init(sets: any WorkoutSetRepository) {
        self.sets = sets
    }

    func execute(limit: Int) async throws -> [WorkoutSet] {
        try await sets.recent(limit: limit)
    }
}
