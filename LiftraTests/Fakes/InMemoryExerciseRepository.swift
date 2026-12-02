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

    func insertUnlessDuplicate(_ exercise: Exercise) -> Exercise? {
        for term in exercise.searchTerms {
            if let duplicate = ExerciseMatcher.exactMatch(in: exercises, name: term) {
                return duplicate
            }
        }
        exercises.append(exercise)
        return nil
    }
}

struct StubBuiltInExerciseSource: BuiltInExerciseSource {
    let exercises: [Exercise]

    func load() -> [Exercise] {
        exercises
    }
}
