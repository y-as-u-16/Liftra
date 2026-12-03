import Foundation
@testable import Liftra

actor InMemoryExerciseRepository: ExerciseRepository {
    private(set) var exercises: [Exercise]
    private(set) var archivedIDs: Set<UUID> = []

    init(exercises: [Exercise] = []) {
        self.exercises = exercises
    }

    func all() -> [Exercise] {
        exercises.filter { !archivedIDs.contains($0.id) }
    }

    func find(ids: [UUID]) -> [Exercise] {
        ids.compactMap { id in exercises.first { $0.id == id } }
    }

    func archived() -> [Exercise] {
        exercises.filter { archivedIDs.contains($0.id) }
    }

    func setArchived(_ isArchived: Bool, id: UUID) -> Bool {
        guard exercises.contains(where: { $0.id == id }), archivedIDs.contains(id) != isArchived else { return false }
        if isArchived {
            archivedIDs.insert(id)
        } else {
            archivedIDs.remove(id)
        }
        return true
    }

    private(set) var restSecondsByID: [UUID: Int] = [:]

    func setDefaultRestSeconds(_ seconds: Int, id: UUID) -> Bool {
        guard exercises.contains(where: { $0.id == id }), restSecondsByID[id] != seconds else { return false }
        restSecondsByID[id] = seconds
        return true
    }

    func insertUnlessDuplicate(_ exercise: Exercise) -> Exercise? {
        for term in exercise.searchTerms {
            if let duplicate = ExerciseMatcher.exactMatch(in: all(), name: term) {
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
