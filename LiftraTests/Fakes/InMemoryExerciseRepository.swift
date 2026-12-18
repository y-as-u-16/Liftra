import Foundation
@testable import Liftra

actor InMemoryExerciseRepository: ExerciseRepository {
    private(set) var exercises: [Exercise]
    private(set) var archivedIDs: Set<UUID> = []
    private(set) var notesByID: [UUID: String] = [:]

    init(exercises: [Exercise] = []) {
        self.exercises = exercises
    }

    func all() -> [Exercise] {
        exercises.filter { !archivedIDs.contains($0.id) }.map(withNote)
    }

    func find(ids: [UUID]) -> [Exercise] {
        ids.compactMap { id in exercises.first { $0.id == id } }.map(withNote)
    }

    func archived() -> [Exercise] {
        exercises.filter { archivedIDs.contains($0.id) }.map(withNote)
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

    func setNote(_ note: String?, id: UUID) -> Bool {
        guard exercises.contains(where: { $0.id == id }), notesByID[id] != note else { return false }
        notesByID[id] = note
        return true
    }

    func setMuscleTargets(_ targets: [MuscleTarget], id: UUID) -> Bool {
        guard let index = exercises.firstIndex(where: { $0.id == id }) else { return false }
        let updated = exercises[index].with(muscleTargets: targets)
        guard updated != exercises[index] else { return false }
        exercises = exercises.enumerated().map { $0.offset == index ? updated : $0.element }
        return true
    }

    func setTrackingType(_ trackingType: TrackingType, id: UUID) -> Bool {
        guard let index = exercises.firstIndex(where: { $0.id == id }),
              exercises[index].trackingType != trackingType else { return false }
        let updated = exercises[index].with(trackingType: trackingType)
        exercises = exercises.enumerated().map { $0.offset == index ? updated : $0.element }
        return true
    }

    private func withNote(_ exercise: Exercise) -> Exercise {
        exercise.with(note: notesByID[exercise.id])
    }

    func insertUnlessDuplicate(
        _ exercise: Exercise, musclesWereChosen: Bool, trackingTypeWasChosen: Bool
    ) -> ExerciseInsertOutcome {
        if let visible = ExerciseMatcher.firstMatch(in: all(), names: exercise.searchTerms) {
            return .duplicate(visible)
        }
        if let hidden = ExerciseMatcher.firstMatch(in: archived(), names: exercise.searchTerms) {
            archivedIDs.remove(hidden.id)
            let restored = hidden.restored(
                as: exercise, musclesWereChosen: musclesWereChosen, trackingTypeWasChosen: trackingTypeWasChosen
            )
            exercises = exercises.map { $0.id == hidden.id ? restored.with(note: nil) : $0 }
            return .restored(restored)
        }
        exercises.append(exercise)
        return .inserted
    }
}

struct StubBuiltInExerciseSource: BuiltInExerciseSource {
    let exercises: [Exercise]

    func load() -> [Exercise] {
        exercises
    }
}
