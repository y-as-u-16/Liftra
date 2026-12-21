import Foundation
import SwiftData

enum WorkoutMapper {
    static func domain(from model: WorkoutModel, breaks: [DateInterval]) -> Workout {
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
            exercises: (model.exercises ?? []).sorted { $0.sortOrder < $1.sortOrder }.map(domain(from:)),
            rest: restTimer(from: model),
            breaks: breaks
        )
    }

    /// Domain の値に合わせてモデルを更新する。子の追加・更新・削除も ID で突き合わせて反映する。
    static func apply(_ workout: Workout, to model: WorkoutModel, in context: ModelContext, now: Date) {
        var changed = Changes()
        changed.set(model, \.name, workout.name)
        changed.set(model, \.startedAt, workout.startedAt)
        changed.set(model, \.finishedAt, workout.finishedAt)
        changed.set(model, \.statusRaw, workout.status.rawValue)
        changed.set(model, \.activeExerciseID, workout.activeExerciseID)
        changed.set(model, \.routineID, workout.routineID)
        changed.set(model, \.note, workout.note)
        changed.set(model, \.restExerciseID, workout.rest?.workoutExerciseID)
        changed.set(model, \.restStartedAt, workout.rest?.startedAt)
        changed.set(model, \.restEndsAt, workout.rest?.endsAt)
        if changed.any { model.updatedAt = now }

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
        // WorkoutExerciseModel は updatedAt を持たないため、変わった値を書くだけでよい。
        Changes.assign(model, \.exerciseID, exercise.exerciseID)
        Changes.assign(model, \.exerciseNameSnapshot, exercise.exerciseName)
        Changes.assign(model, \.sortOrder, exercise.sortOrder)
        Changes.assign(model, \.restSeconds, exercise.restSeconds)
        Changes.assign(model, \.note, exercise.note)

        let existing = byID(model.sets ?? [])
        let kept = exercise.sets.map { set in
            let target = existing[set.id] ?? inserted(WorkoutSetModel(id: set.id), into: context)
            var setChanges = Changes()
            setChanges.set(target, \.sortOrder, set.sortOrder)
            setChanges.set(target, \.weightKg, set.weightKg)
            setChanges.set(target, \.reps, set.reps)
            setChanges.set(target, \.durationSeconds, set.durationSeconds)
            setChanges.set(target, \.setTypeRaw, set.setType.rawValue)
            setChanges.set(target, \.completedAt, set.completedAt)
            setChanges.set(target, \.sourceRaw, set.source.rawValue)
            if setChanges.any { target.updatedAt = now }
            return target
        }
        deleteMissing(from: model.sets ?? [], keeping: kept, in: context)
        model.sets = kept
    }

    /// 値が変わった属性だけを書き込む。同じ値でも代入すると変更扱いになり、
    /// 将来の CloudKit 同期で記録のたびに全セットを送り直すことになるため。
    private struct Changes {
        private(set) var any = false

        mutating func set<Model, Value: Equatable>(_ model: Model, _ keyPath: ReferenceWritableKeyPath<Model, Value>, _ value: Value) {
            if Self.assign(model, keyPath, value) { any = true }
        }

        @discardableResult
        static func assign<Model, Value: Equatable>(_ model: Model, _ keyPath: ReferenceWritableKeyPath<Model, Value>, _ value: Value) -> Bool {
            guard model[keyPath: keyPath] != value else { return false }
            model[keyPath: keyPath] = value
            return true
        }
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

extension WorkoutMapper {
    fileprivate static func restTimer(from model: WorkoutModel) -> RestTimer? {
        guard let exerciseID = model.restExerciseID, let startedAt = model.restStartedAt, let endsAt = model.restEndsAt else {
            return nil
        }
        return RestTimer(workoutExerciseID: exerciseID, startedAt: startedAt, endsAt: endsAt)
    }
}
