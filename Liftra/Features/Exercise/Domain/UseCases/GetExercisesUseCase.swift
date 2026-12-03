import Foundation

struct GetExercisesUseCase: Sendable {
    private let repository: any ExerciseRepository

    init(repository: any ExerciseRepository) {
        self.repository = repository
    }

    func all() async throws -> [Exercise] {
        try await repository.all()
    }

    /// 記録の集計用。一覧から外した種目も記録には残っているため含める。
    func allIncludingArchived() async throws -> [Exercise] {
        try await repository.all() + repository.archived()
    }

    func archived() async throws -> [Exercise] {
        try await repository.archived()
    }

    func find(ids: [UUID]) async throws -> [Exercise] {
        try await repository.find(ids: ids)
    }
}
