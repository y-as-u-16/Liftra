import Foundation
import SwiftData

// actor にすることで、Siri と画面から同時に記録されても保存が直列化される（設計書 8.4）。
@ModelActor
actor SwiftDataWorkoutSetRepository: WorkoutSetRepository {
    func save(_ set: WorkoutSet) throws {
        modelContext.insert(WorkoutSetModel(set: set))
        try modelContext.saveOrRollback()
    }

    func latest() throws -> WorkoutSet? {
        try recent(limit: 1).first
    }

    func recent(limit: Int) throws -> [WorkoutSet] {
        try fetchNewest(limit: limit).compactMap(\.domain)
    }

    func deleteLatest() throws -> WorkoutSet? {
        guard let model = try fetchNewest(limit: 1).first, let removed = model.domain else { return nil }
        modelContext.delete(model)
        try modelContext.saveOrRollback()
        return removed
    }

    // 重量などが欠けた行（将来の同期や未完了セット）は記録として扱わない。
    // ここで除いておかないと、取り消しが欠けた行を消して「記録なし」と答えてしまう。
    private func fetchNewest(limit: Int) throws -> [WorkoutSetModel] {
        var descriptor = FetchDescriptor<WorkoutSetModel>(
            predicate: #Predicate { $0.weightKg != nil && $0.reps != nil && $0.completedAt != nil },
            sortBy: [SortDescriptor(\.createdAt, order: .reverse)]
        )
        descriptor.fetchLimit = limit
        return try modelContext.fetch(descriptor)
    }
}
