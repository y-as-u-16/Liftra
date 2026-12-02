struct SearchExercisesUseCase: Sendable {
    private let repository: any ExerciseRepository

    init(repository: any ExerciseRepository) {
        self.repository = repository
    }

    func execute(query: String) async throws -> [Exercise] {
        ExerciseMatcher.search(try await repository.all(), query: query)
    }
}
