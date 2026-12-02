import Foundation

struct GetExercisesUseCase: Sendable {
    private let repository: any ExerciseRepository

    init(repository: any ExerciseRepository) {
        self.repository = repository
    }

    func all() async throws -> [Exercise] {
        try await repository.all()
    }

    func find(ids: [UUID]) async throws -> [Exercise] {
        try await repository.find(ids: ids)
    }
}
