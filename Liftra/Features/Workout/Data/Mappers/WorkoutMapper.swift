import Foundation
import SwiftData

enum WorkoutMapper {
    static func domain(from model: WorkoutModel) -> Workout {
        Workout(
            id: model.id,
            name: model.name,
            startedAt: model.startedAt,
            finishedAt: model.finishedAt,
            // 未知の値は「中止」として扱い、履歴や週の回数に数えない。
            status: WorkoutStatus(rawValue: model.statusRaw) ?? .cancelled,
            activeExerciseID: model.activeExerciseID,
            routineID: model.routineID,
            note: model.note,
            exercises: (model.exercises ?? []).sorted { $0.sortOrder < $1.sortOrder }.map(domain(from:))
        )
    }

    /// Domain の値に合わせてモデルを更新する。子の追加・更新・削除も ID で突き合わせて反映する。
    static func apply(_ workout: Workout, to model: WorkoutModel, in context: ModelContext, now: Date) {
        model.name = workout.name
        model.startedAt = workout.startedAt
        model.finishedAt = workout.finishedAt
        model.statusRaw = workout.status.rawValue
        model.activeExerciseID = workout.activeExerciseID
        model.routineID = workout.routineID
        model.note = workout.note
        model.updatedAt = now

        let existing = byID(model.exercises ?? [])
        let kept = workout.exercises.map { exercise in
            let target = existing[exercise.id] ?? inserted(WorkoutExerciseModel(id: exercise.id), into: context)
            apply(exercise, to: target, in: context, now: now)
            return target
        }
        deleteMissing(from: model.exercises ?? [], keeping: kept, in: context)
        model.exercises = kept
    }

    private static func domain(from model: WorkoutExerciseModel) -> WorkoutExercise {
        WorkoutExercise(
            id: model.id,
            exerciseID: model.exerciseID,
            exerciseName: model.exerciseNameSnapshot,
            sortOrder: model.sortOrder,
            restSeconds: model.restSeconds,
            note: model.note,
            sets: (model.sets ?? []).sorted { $0.sortOrder < $1.sortOrder }.map(domain(from:))
        )
    }

    private static func domain(from model: WorkoutSetModel) -> WorkoutSet {
        WorkoutSet(
            id: model.id,
            sortOrder: model.sortOrder,
            weightKg: model.weightKg,
            reps: model.reps,
            durationSeconds: model.durationSeconds,
            setType: SetType(rawValue: model.setTypeRaw) ?? .normal,
            completedAt: model.completedAt,
            source: RecordSource(rawValue: model.sourceRaw) ?? .imported
        )
    }

    private static func apply(_ exercise: WorkoutExercise, to model: WorkoutExerciseModel, in context: ModelContext, now: Date) {
        model.exerciseID = exercise.exerciseID
        model.exerciseNameSnapshot = exercise.exerciseName
        model.sortOrder = exercise.sortOrder
        model.restSeconds = exercise.restSeconds
        model.note = exercise.note

        let existing = byID(model.sets ?? [])
        let kept = exercise.sets.map { set in
            let target = existing[set.id] ?? inserted(WorkoutSetModel(id: set.id), into: context)
            target.sortOrder = set.sortOrder
            target.weightKg = set.weightKg
            target.reps = set.reps
            target.durationSeconds = set.durationSeconds
            target.setTypeRaw = set.setType.rawValue
            target.completedAt = set.completedAt
            target.sourceRaw = set.source.rawValue
            target.updatedAt = now
            return target
        }
        deleteMissing(from: model.sets ?? [], keeping: kept, in: context)
        model.sets = kept
    }

    private static func byID<Model: PersistentModel & Identifiable<UUID>>(_ models: [Model]) -> [UUID: Model] {
        Dictionary(models.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
    }

    private static func inserted<Model: PersistentModel>(_ model: Model, into context: ModelContext) -> Model {
        context.insert(model)
        return model
    }

    private static func deleteMissing<Model: PersistentModel & Identifiable<UUID>>(
        from current: [Model],
        keeping kept: [Model],
        in context: ModelContext
    ) {
        let keptIDs = Set(kept.map(\.id))
        for model in current where !keptIDs.contains(model.id) {
            context.delete(model)
        }
    }
}
