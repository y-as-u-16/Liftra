import AppIntents
import Foundation

struct ExerciseQuery: EntityStringQuery {
    @Dependency private var dependencies: AppDependencies

    func entities(for identifiers: [UUID]) async throws -> [ExerciseAppEntity] {
        try await dependencies.getExercises.find(ids: identifiers).map { ExerciseAppEntity(exercise: $0) }
    }

    func entities(matching string: String) async throws -> [ExerciseAppEntity] {
        try await dependencies.searchExercises.execute(query: string).map { ExerciseAppEntity(exercise: $0) }
    }

    func suggestedEntities() async throws -> [ExerciseAppEntity] {
        try await dependencies.getExercises.all().map { ExerciseAppEntity(exercise: $0) }
    }
}
