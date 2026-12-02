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
        return try modelContext.fetch(descriptor).map(\.domain)
    }

    func find(ids: [UUID]) throws -> [Exercise] {
        try ensureBuiltIns()
        let descriptor = FetchDescriptor<ExerciseModel>(predicate: #Predicate { ids.contains($0.id) })
        let found = try modelContext.fetch(descriptor).map(\.domain)
        return ids.compactMap { id in found.first { $0.id == id } }
    }

    func insertUnlessDuplicate(_ exercise: Exercise) throws -> Exercise? {
        let existing = try all()
        for term in exercise.searchTerms {
            if let duplicate = ExerciseMatcher.exactMatch(in: existing, name: term) {
                return duplicate
            }
        }
        modelContext.insert(ExerciseModel(exercise: exercise, now: Date()))
        try modelContext.saveOrRollback()
        return nil
    }

    // Siri が初回起動の直後に種目を問い合わせることがあるため、起動時の非同期処理ではなく
    // 初回アクセス時に投入する。actor 内なので二重投入は起きない。
    private func ensureBuiltIns() throws {
        guard !hasEnsuredBuiltIns else { return }

        let existingKeys = Set(try modelContext.fetch(FetchDescriptor<ExerciseModel>()).compactMap(\.masterKey))
        let missing = try builtIns.load().filter { exercise in
            guard let key = exercise.masterKey else { return false }
            return !existingKeys.contains(key)
        }
        let now = Date()
        for exercise in missing {
            modelContext.insert(ExerciseModel(exercise: exercise, now: now))
        }
        if !missing.isEmpty {
            try modelContext.saveOrRollback()
        }
        hasEnsuredBuiltIns = true
    }
}
