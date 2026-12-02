import Foundation

protocol ExerciseRepository: Sendable {
    func all() async throws -> [Exercise]
    func find(ids: [UUID]) async throws -> [Exercise]
    func insert(_ exercise: Exercise) async throws
}

extension ExerciseRepository {
    func find(id: UUID) async throws -> Exercise? {
        try await find(ids: [id]).first
    }
}

protocol BuiltInExerciseSource: Sendable {
    func load() throws -> [Exercise]
}
