import Foundation
@testable import Liftra

actor InMemoryRoutineRepository: RoutineRepository {
    private(set) var routines: [Routine]
    private(set) var slots: [UUID] = []

    init(routines: [Routine] = [], rotation: [UUID] = []) {
        self.routines = routines
        slots = rotation
    }

    func rotation() -> [UUID] {
        slots.isEmpty ? all().map(\.id) : slots
    }

    func saveRotation(_ routineIDs: [UUID]) {
        slots = routineIDs
    }

    func all() -> [Routine] {
        routines.sorted { $0.sortOrder < $1.sortOrder }
    }

    func find(id: UUID) -> Routine? {
        routines.first { $0.id == id }
    }

    func save(_ routine: Routine) {
        if let index = routines.firstIndex(where: { $0.id == routine.id }) {
            var keepingOrder = routine
            keepingOrder.sortOrder = routines[index].sortOrder
            routines[index] = keepingOrder
        } else {
            var appended = routine
            appended.sortOrder = (routines.map(\.sortOrder).max() ?? -1) + 1
            routines.append(appended)
            if !slots.isEmpty { slots.append(routine.id) }
        }
    }

    func update(id: UUID, _ transform: @Sendable (Routine) throws -> Routine) throws {
        guard let routine = find(id: id) else { throw RoutineError.routineNotFound }
        save(try transform(routine))
    }

    func delete(id: UUID) {
        routines.removeAll { $0.id == id }
        slots.removeAll { $0 == id }
    }

    func reorder(ids: [UUID]) {
        routines = routines.map { routine in
            var reordered = routine
            reordered.sortOrder = ids.firstIndex(of: routine.id) ?? routine.sortOrder
            return reordered
        }
    }

    func replaceAll(with routines: [Routine]) {
        self.routines = routines
        slots = []
    }
}

extension Routine {
    static func fixture(
        name: String = "胸の日",
        muscles: [MuscleGroup] = [.chest],
        exercises: [(Exercise, Int)] = [(.benchPress, 3)],
        sortOrder: Int = 0
    ) -> Routine {
        Routine(
            id: UUID(),
            name: name,
            targetMuscles: muscles,
            exercises: exercises.enumerated().map { index, pair in
                RoutineExercise(
                    id: UUID(),
                    exerciseID: pair.0.id,
                    setCount: pair.1,
                    targetWeightKg: nil,
                    targetReps: 8,
                    restSeconds: nil,
                    sortOrder: index
                )
            },
            sortOrder: sortOrder
        )
    }
}
