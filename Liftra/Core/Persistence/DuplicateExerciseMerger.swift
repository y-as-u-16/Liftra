import Foundation
import SwiftData

/// 同梱の種目と同じ正式名の自作の種目を、1つの種目にまとめる（Issue #148）。
/// 記録の参照先を書き換えるため、どのリポジトリも記録を読んでいない起動時に、1回の保存で終える。
struct DuplicateExerciseMerger {
    private let context: ModelContext

    init(container: ModelContainer) {
        context = ModelContext(container)
        context.autosaveEnabled = false
    }

    /// 残すのは自作の側。ID を変えないので、同梱の種目がまだ入っていなければ参照の書き換えも要らない。
    /// - Parameter willSave: 保存の直前に、消える種目の ID と残す種目の ID の対応を渡す。
    func run(catalog loadCatalog: () throws -> [Exercise], willSave: ([UUID: UUID]) throws -> Void = { _ in }) throws {
        var customs = try context.fetch(FetchDescriptor<ExerciseModel>(
            predicate: #Predicate { $0.isCustom && $0.masterKey == nil },
            sortBy: [SortDescriptor(\.createdAt)]
        ))
        guard !customs.isEmpty else { return }

        let builtIns = try context.fetch(FetchDescriptor<ExerciseModel>(predicate: #Predicate { $0.masterKey != nil }))
        var replacements: [UUID: UUID] = [:]
        do {
            for bundled in try loadCatalog() {
                let sameName = customs.filter { Self.haveSameName($0.names, bundled.names) }
                guard let kept = sameName.first(where: { !$0.isArchived }) ?? sameName.first else { continue }
                customs.removeAll { sameName.contains($0) }
                let merged = sameName.filter { $0 !== kept } + builtIns.filter { $0.masterKey == bundled.masterKey }

                adopt(kept, as: bundled, merging: merged)
                try mergeNotes(of: [kept] + merged)
                for exercise in merged {
                    try moveWorkouts(from: exercise.id, to: kept.id)
                    try moveRoutines(from: exercise.id, to: kept.id)
                    replacements[exercise.id] = kept.id
                    context.delete(exercise)
                }
            }
            guard context.hasChanges else { return }
            try willSave(replacements)
        } catch {
            context.rollback()
            throw error
        }
        try context.saveOrRollback()
    }

    /// 別名まで比べると、「インクライン」のような広い呼び名で別の種目をまとめてしまう。
    private static func haveSameName(_ lhs: [String: String], _ rhs: [String: String]) -> Bool {
        !Set(lhs.values.map(ExerciseMatcher.normalize)).isDisjoint(with: rhs.values.map(ExerciseMatcher.normalize))
    }

    /// 利用者が決めた部位・記録方式・休憩時間を残し、決めていないところだけ同梱の値にする。
    private func adopt(_ kept: ExerciseModel, as bundled: Exercise, merging merged: [ExerciseModel]) {
        let candidates = [kept] + merged
        if let chosen = candidates.first(where: \.hasChosenMuscles) {
            kept.muscleGroupRaw = chosen.muscleGroupRaw
            kept.secondaryMusclesRaw = chosen.secondaryMusclesRaw
            kept.muscleTargetsRaw = chosen.muscleTargetsRaw
            kept.hasCustomMuscles = true
        } else {
            kept.apply(muscles: bundled)
        }
        // 記録した値の意味が変わるため、利用者が変えていない記録方式も同梱には合わせず、自作のままにする。
        let changedTracking = candidates.first { exercise in
            exercise.trackingTypeRaw != (exercise.isCustom ? TrackingType.weightAndReps : bundled.trackingType).rawValue
        }
        kept.trackingTypeRaw = changedTracking?.trackingTypeRaw ?? kept.trackingTypeRaw
        kept.defaultRestSeconds = candidates.lazy.compactMap(\.defaultRestSeconds).first ?? bundled.defaultRestSeconds
        // 器具を自重にすると、記録した重量が「足した重り」に変わり、これまでの自己ベストが消える。
        if kept.equipmentRaw == Equipment.other.rawValue, bundled.equipment != .bodyweight {
            kept.equipmentRaw = bundled.equipment.rawValue
        }
        kept.isArchived = candidates.allSatisfy(\.isArchived)
        kept.names = bundled.names
        kept.aliases = bundled.aliases
        kept.masterKey = bundled.masterKey
        kept.isCustom = false
        kept.updatedAt = Date()
    }

    private func mergeNotes(of exercises: [ExerciseModel]) throws {
        guard let kept = exercises.first, exercises.count > 1 else { return }
        let ids = exercises.map(\.id)
        let rows = try context.fetch(FetchDescriptor<ExerciseNoteModel>(
            predicate: #Predicate { ids.contains($0.exerciseID) },
            sortBy: [SortDescriptor(\.updatedAt, order: .reverse)]
        ))
        guard rows.contains(where: { $0.exerciseID != kept.id }), let latest = rows.first?.updatedAt else { return }
        let texts = ids.compactMap { id in rows.first { $0.exerciseID == id }?.text }
        rows.forEach(context.delete)
        context.insert(ExerciseNoteModel(exerciseID: kept.id, text: Self.joined(texts), updatedAt: latest))
    }

    private func moveWorkouts(from oldID: UUID, to newID: UUID) throws {
        let moved = try context.fetch(FetchDescriptor<WorkoutExerciseModel>(predicate: #Predicate { $0.exerciseID == oldID }))
        for exercise in moved {
            exercise.exerciseID = newID
            guard let workout = exercise.workout else { continue }
            let same = (workout.exercises ?? []).filter { $0.exerciseID == newID }.sorted { $0.sortOrder < $1.sortOrder }
            guard let first = same.first else { continue }
            for other in same.dropFirst() {
                merge(other, into: first, of: workout)
            }
        }
    }

    /// 1つのトレーニングに同じ種目は1つという前提で、前回の記録や自己ベストを読んでいるため。
    private func merge(_ other: WorkoutExerciseModel, into first: WorkoutExerciseModel, of workout: WorkoutModel) {
        let sets = [first, other].flatMap { ($0.sets ?? []).sorted { $0.sortOrder < $1.sortOrder } }
        // 先に移しておかないと、種目を消すときにセットも一緒に消える。
        other.sets = []
        first.sets = sets
        for (index, set) in sets.enumerated() {
            set.sortOrder = index
        }
        let notes = [first.note, other.note].compactMap { $0 }
        first.note = notes.isEmpty ? nil : Self.joined(notes)
        if workout.activeExerciseID == other.id { workout.activeExerciseID = first.id }
        if workout.restExerciseID == other.id { workout.restExerciseID = first.id }
        workout.exercises = (workout.exercises ?? []).filter { $0 !== other }
        context.delete(other)
    }

    private func moveRoutines(from oldID: UUID, to newID: UUID) throws {
        let moved = try context.fetch(FetchDescriptor<RoutineExerciseModel>(predicate: #Predicate { $0.exerciseID == oldID }))
        for exercise in moved {
            exercise.exerciseID = newID
            guard let routine = exercise.routine else { continue }
            let same = (routine.exercises ?? []).filter { $0.exerciseID == newID }.sorted { $0.sortOrder < $1.sortOrder }
            guard let first = same.first else { continue }
            for other in same.dropFirst() {
                first.setCount = min(first.setCount + other.setCount, Routine.setCountRange.upperBound)
                first.targetWeightKg = first.targetWeightKg ?? other.targetWeightKg
                first.targetReps = first.targetReps ?? other.targetReps
                first.restSeconds = first.restSeconds ?? other.restSeconds
                routine.exercises = (routine.exercises ?? []).filter { $0 !== other }
                context.delete(other)
            }
        }
    }

    private static func joined(_ texts: [String]) -> String {
        texts.reduce(into: [String]()) { unique, text in
            if !unique.contains(text) { unique.append(text) }
        }
        .joined(separator: "\n")
    }
}

private extension ExerciseModel {
    /// 自作の種目は、部位を選ばずに作ると「その他」になる。
    var hasChosenMuscles: Bool {
        hasCustomMuscles || (isCustom && (!muscleTargetsRaw.isEmpty || muscleGroupRaw != MuscleGroup.other.rawValue))
    }
}
