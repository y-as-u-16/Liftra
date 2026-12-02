import Foundation
@testable import Liftra

actor InMemoryExerciseRepository: ExerciseRepository {
    private(set) var exercises: [Exercise]

    init(exercises: [Exercise] = []) {
        self.exercises = exercises
    }

    func all() -> [Exercise] {
        exercises
    }

    func find(ids: [UUID]) -> [Exercise] {
        ids.compactMap { id in exercises.first { $0.id == id } }
    }

    func insert(_ exercise: Exercise) {
        exercises.append(exercise)
    }
}

struct StubBuiltInExerciseSource: BuiltInExerciseSource {
    let exercises: [Exercise]

    func load() -> [Exercise] {
        exercises
    }
}
