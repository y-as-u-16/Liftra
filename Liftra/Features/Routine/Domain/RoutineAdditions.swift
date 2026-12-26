import Foundation

/// 記録した種目のうち、元のルーティンに入っていないもの（Issue #146）。
struct RoutineAdditions: Equatable, Sendable {
    struct Item: Identifiable, Equatable, Sendable {
        let exerciseID: UUID
        let exerciseName: String
        /// ルーティンに入れるときの予定のセット数。
        let setCount: Int
        var isAdded = false

        var id: UUID { exerciseID }
    }

    let routineID: UUID
    let routineName: String
    let items: [Item]

    func marking(_ exerciseID: UUID) -> RoutineAdditions {
        RoutineAdditions(routineID: routineID, routineName: routineName, items: items.map { item in
            guard item.exerciseID == exerciseID else { return item }
            var added = item
            added.isAdded = true
            return added
        })
    }
}

extension Routine {
    /// すでに入っている種目なら何も変えない。
    /// 部位は主なものだけ加える。補助まで入れると関係の薄い部位まで点くため（Issue #114）。
    func adding(_ exercise: Exercise, setCount: Int) -> Routine {
        guard !exercises.contains(where: { $0.exerciseID == exercise.id }) else { return self }
        var updated = self
        updated.exercises.append(
            RoutineExercise(
                id: UUID(),
                exerciseID: exercise.id,
                setCount: setCount,
                targetWeightKg: nil,
                targetReps: nil,
                restSeconds: nil,
                sortOrder: exercises.count
            )
        )
        if exercise.mainGroup != .other, !targetMuscles.contains(exercise.mainGroup) {
            updated.targetMuscles.append(exercise.mainGroup)
        }
        return updated
    }
}

struct GetRoutineAdditionsUseCase: Sendable {
    private let routines: any RoutineRepository
    private let exercises: any ExerciseRepository

    init(routines: any RoutineRepository, exercises: any ExerciseRepository) {
        self.routines = routines
        self.exercises = exercises
    }

    /// 足せる種目が無ければ nil（ルーティン無しで始めた・ルーティンが消えている場合も）。
    func execute(for workout: Workout) async throws -> RoutineAdditions? {
        guard let routineID = workout.routineID, let routine = try await routines.find(id: routineID) else { return nil }
        let planned = Set(routine.exercises.map(\.exerciseID))
        // 非表示の種目はルーティンに入れても一覧から選べないため、見えている種目だけを挙げる。
        let visible = Set(try await exercises.all().map(\.id))
        let items = workout.orderedExercises
            .filter { !$0.completedSets.isEmpty && !planned.contains($0.exerciseID) && visible.contains($0.exerciseID) }
            .map { exercise in
                let workingSets = exercise.completedSets.count { $0.setType != .warmup }
                let range = Routine.setCountRange
                return RoutineAdditions.Item(
                    exerciseID: exercise.exerciseID,
                    exerciseName: exercise.exerciseName,
                    setCount: min(max(workingSets, range.lowerBound), range.upperBound)
                )
            }
        return items.isEmpty ? nil : RoutineAdditions(routineID: routineID, routineName: routine.name, items: items)
    }
}

struct AddExerciseToRoutineUseCase: Sendable {
    private let routines: any RoutineRepository
    private let exercises: any ExerciseRepository

    init(routines: any RoutineRepository, exercises: any ExerciseRepository) {
        self.routines = routines
        self.exercises = exercises
    }

    func execute(exerciseID: UUID, setCount: Int, to routineID: UUID) async throws {
        guard let exercise = try await exercises.find(id: exerciseID) else { throw WorkoutError.exerciseNotFound }
        try await routines.update(id: routineID) { try $0.adding(exercise, setCount: setCount).validated() }
    }
}
