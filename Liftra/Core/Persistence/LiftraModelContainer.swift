import SwiftData

enum LiftraModelContainer {
    static func make(inMemory: Bool = false) throws -> ModelContainer {
        let schema = Schema([ExerciseModel.self, WorkoutSetModel.self])
        let configuration = ModelConfiguration(schema: schema, isStoredInMemoryOnly: inMemory)
        return try ModelContainer(for: schema, configurations: [configuration])
    }
}
