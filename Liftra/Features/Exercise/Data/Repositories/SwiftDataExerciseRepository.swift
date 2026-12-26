import Foundation
import SwiftData

actor SwiftDataExerciseRepository: ExerciseRepository, ModelActor {
    nonisolated let modelExecutor: any ModelExecutor
    nonisolated let modelContainer: ModelContainer

    private let builtIns: any BuiltInExerciseSource
    private var hasEnsuredBuiltIns = false

    // @ModelActor マクロは独自の依存を受け取る init を作れないため、展開後の形を手で書く。
    init(modelContainer: ModelContainer, builtIns: any BuiltInExerciseSource) {
        self.modelExecutor = DefaultSerialModelExecutor(modelContext: ModelContext(modelContainer))
        self.modelContainer = modelContainer
        self.builtIns = builtIns
    }

    func all() throws -> [Exercise] {
        try ensureBuiltIns()
        let descriptor = FetchDescriptor<ExerciseModel>(
            predicate: #Predicate { !$0.isArchived },
            sortBy: [SortDescriptor(\.createdAt)]
        )
        return try withNotes(modelContext.fetch(descriptor).map(\.domain))
    }

    func find(ids: [UUID]) throws -> [Exercise] {
        try ensureBuiltIns()
        let descriptor = FetchDescriptor<ExerciseModel>(predicate: #Predicate { ids.contains($0.id) })
        let found = try withNotes(modelContext.fetch(descriptor).map(\.domain))
        return ids.compactMap { id in found.first { $0.id == id } }
    }

    func archived() throws -> [Exercise] {
        try ensureBuiltIns()
        let descriptor = FetchDescriptor<ExerciseModel>(
            predicate: #Predicate { $0.isArchived },
            sortBy: [SortDescriptor(\.createdAt)]
        )
        return try withNotes(modelContext.fetch(descriptor).map(\.domain))
    }

    func setArchived(_ isArchived: Bool, id: UUID) throws -> Bool {
        try ensureBuiltIns()
        let descriptor = FetchDescriptor<ExerciseModel>(predicate: #Predicate { $0.id == id })
        guard let model = try modelContext.fetch(descriptor).first, model.isArchived != isArchived else { return false }
        model.isArchived = isArchived
        model.updatedAt = Date()
        try modelContext.saveOrRollback()
        return true
    }

    func setDefaultRestSeconds(_ seconds: Int, id: UUID) throws -> Bool {
        try ensureBuiltIns()
        let descriptor = FetchDescriptor<ExerciseModel>(predicate: #Predicate { $0.id == id })
        guard let model = try modelContext.fetch(descriptor).first, model.defaultRestSeconds != seconds else { return false }
        model.defaultRestSeconds = seconds
        model.updatedAt = Date()
        try modelContext.saveOrRollback()
        return true
    }

    func setNote(_ note: String?, id: UUID) throws -> Bool {
        try ensureBuiltIns()
        let exercises = FetchDescriptor<ExerciseModel>(predicate: #Predicate { $0.id == id })
        guard try modelContext.fetchCount(exercises) > 0 else { return false }
        let notes = FetchDescriptor<ExerciseNoteModel>(
            predicate: #Predicate { $0.exerciseID == id },
            sortBy: [SortDescriptor(\.updatedAt, order: .reverse)]
        )
        let rows = try modelContext.fetch(notes)
        let existing = rows.first
        let duplicates = rows.dropFirst()
        guard existing?.text != note || !duplicates.isEmpty else { return false }
        duplicates.forEach(modelContext.delete)
        switch (existing, note) {
        case (let model?, let text?):
            model.text = text
            model.updatedAt = Date()
        case (let model?, nil):
            modelContext.delete(model)
        case (nil, let text?):
            modelContext.insert(ExerciseNoteModel(exerciseID: id, text: text, updatedAt: Date()))
        case (nil, nil):
            return false
        }
        try modelContext.saveOrRollback()
        return true
    }

    func setMuscleTargets(_ targets: [MuscleTarget], id: UUID) throws -> Bool {
        try ensureBuiltIns()
        let descriptor = FetchDescriptor<ExerciseModel>(predicate: #Predicate { $0.id == id })
        guard let model = try modelContext.fetch(descriptor).first else { return false }
        let current = model.domain
        let updated = current.with(muscleTargets: targets)
        guard updated.muscleTargets != current.muscleTargets || updated.muscleGroup != current.muscleGroup else { return false }
        model.apply(muscles: updated)
        model.hasCustomMuscles = true
        model.updatedAt = Date()
        try modelContext.saveOrRollback()
        return true
    }

    func setTrackingType(_ trackingType: TrackingType, id: UUID) throws -> Bool {
        try ensureBuiltIns()
        let descriptor = FetchDescriptor<ExerciseModel>(predicate: #Predicate { $0.id == id })
        guard let model = try modelContext.fetch(descriptor).first,
              model.trackingTypeRaw != trackingType.rawValue else { return false }
        model.trackingTypeRaw = trackingType.rawValue
        model.updatedAt = Date()
        try modelContext.saveOrRollback()
        return true
    }

    private func withNotes(_ exercises: [Exercise]) throws -> [Exercise] {
        let notes = try modelContext.fetch(
            FetchDescriptor<ExerciseNoteModel>(sortBy: [SortDescriptor(\.updatedAt, order: .reverse)])
        )
        guard !notes.isEmpty else { return exercises }
        let textByID = Dictionary(notes.map { ($0.exerciseID, $0.text) }, uniquingKeysWith: { first, _ in first })
        return exercises.map { $0.with(note: textByID[$0.id]) }
    }

    func insertUnlessDuplicate(
        _ exercise: Exercise, musclesWereChosen: Bool, trackingTypeWasChosen: Bool
    ) throws -> ExerciseInsertOutcome {
        if let visible = ExerciseMatcher.firstMatch(in: try all(), names: exercise.searchTerms) {
            return .duplicate(visible)
        }
        if let hidden = ExerciseMatcher.firstMatch(in: try archived(), names: exercise.searchTerms) {
            return .restored(try restore(
                hidden, as: exercise, musclesWereChosen: musclesWereChosen, trackingTypeWasChosen: trackingTypeWasChosen
            ))
        }
        modelContext.insert(ExerciseModel(exercise: exercise, now: Date()))
        try modelContext.saveOrRollback()
        return .inserted
    }

    private func restore(
        _ hidden: Exercise, as requested: Exercise, musclesWereChosen: Bool, trackingTypeWasChosen: Bool
    ) throws -> Exercise {
        let restored = hidden.restored(
            as: requested, musclesWereChosen: musclesWereChosen, trackingTypeWasChosen: trackingTypeWasChosen
        )
        let id = hidden.id
        let descriptor = FetchDescriptor<ExerciseModel>(predicate: #Predicate { $0.id == id })
        guard let model = try modelContext.fetch(descriptor).first else { return hidden }
        model.isArchived = false
        model.names = restored.names
        model.trackingTypeRaw = restored.trackingType.rawValue
        if restored.muscleTargets != hidden.muscleTargets {
            model.apply(muscles: restored)
        }
        model.updatedAt = Date()
        try modelContext.saveOrRollback()
        return restored
    }

    // Siri が初回起動の直後に種目を問い合わせることがあるため、起動時の非同期処理ではなく
    // 初回アクセス時に投入する。actor 内なので二重投入は起きない。
    private func ensureBuiltIns() throws {
        guard !hasEnsuredBuiltIns else { return }

        let existing = try modelContext.fetch(FetchDescriptor<ExerciseModel>())
        let existingByKey = Dictionary(existing.compactMap { model in model.masterKey.map { ($0, model) } }, uniquingKeysWith: { first, _ in first })
        let catalog = try builtIns.load()
        let missing = catalog.filter { exercise in
            guard let key = exercise.masterKey else { return false }
            return existingByKey[key] == nil
        }
        let now = Date()
        for exercise in missing {
            modelContext.insert(ExerciseModel(exercise: exercise, now: now))
        }
        // 投入済みの標準種目は作り直さないため、後から同梱データで変えた別名や部位、足した休憩時間はここで合わせる。
        // 利用者が部位を変えた種目は、その部位を残す。
        var backfilled = false
        for exercise in catalog {
            guard let key = exercise.masterKey, let model = existingByKey[key] else { continue }
            let stored = model.domain
            if !model.hasCustomMuscles, stored.muscleTargets != exercise.muscleTargets {
                model.apply(muscles: exercise)
                backfilled = true
            }
            // 別名は利用者が変えられないので、いつも同梱データに合わせる。別の種目に移した呼び名が残ると、検索と Siri で取り違える。
            if model.aliases != exercise.aliases {
                model.aliases = exercise.aliases
                backfilled = true
            }
            if model.defaultRestSeconds == nil, let seconds = exercise.defaultRestSeconds {
                model.defaultRestSeconds = seconds
                backfilled = true
            }
        }
        if !missing.isEmpty || backfilled {
            try modelContext.saveOrRollback()
        }
        hasEnsuredBuiltIns = true
    }
}
