import Foundation
import SwiftData

enum WorkoutRepositoryError: Error {
    /// transform が実施中とは別のトレーニングを返した。実施中を2件にしないための防御。
    case activeWorkoutReplaced
    /// 実施中が無いのに、実施中ではないトレーニングを新しく保存しようとした。
    case newWorkoutNotInProgress
}

// actor なので、Siri と画面からの書き込みは到着順に1件ずつ処理される（設計書 8.4）。
// インスタンスは AppDependencies で1つだけ作る（ARCHITECTURE.md「並行性」）。
@ModelActor
actor SwiftDataWorkoutRepository: WorkoutRepository {
    private static let inProgress = WorkoutStatus.inProgress.rawValue
    private static let completedRaw = WorkoutStatus.completed.rawValue

    func active() throws -> Workout? {
        try fetchActiveModel().map(WorkoutMapper.domain(from:))
    }

    func recentCompleted(limit: Int) throws -> [Workout] {
        let completed = Self.completedRaw
        var descriptor = FetchDescriptor<WorkoutModel>(
            predicate: #Predicate { $0.statusRaw == completed },
            sortBy: [SortDescriptor(\.startedAt, order: .reverse)]
        )
        descriptor.fetchLimit = limit
        return try modelContext.fetch(descriptor).map(WorkoutMapper.domain(from:))
    }

    func completed(since date: Date) throws -> [Workout] {
        let completed = Self.completedRaw
        let descriptor = FetchDescriptor<WorkoutModel>(
            predicate: #Predicate { $0.statusRaw == completed && $0.startedAt >= date },
            sortBy: [SortDescriptor(\.startedAt, order: .reverse)]
        )
        return try modelContext.fetch(descriptor).map(WorkoutMapper.domain(from:))
    }

    // 新しい順に少しずつ読み、見つかった時点で止める。履歴が増えても読む量は直近の分で済む。
    func latestCompleted(containing exerciseID: UUID) throws -> Workout? {
        let completed = Self.completedRaw
        var descriptor = FetchDescriptor<WorkoutModel>(
            predicate: #Predicate { $0.statusRaw == completed },
            sortBy: [SortDescriptor(\.startedAt, order: .reverse)]
        )
        descriptor.fetchLimit = Self.pageSize

        while true {
            let page = try modelContext.fetch(descriptor)
            let found = page.first { workout in
                (workout.exercises ?? []).contains { exercise in
                    exercise.exerciseID == exerciseID && (exercise.sets ?? []).contains { $0.completedAt != nil }
                }
            }
            if let found { return WorkoutMapper.domain(from: found) }
            guard page.count == Self.pageSize else { return nil }
            descriptor.fetchOffset = (descriptor.fetchOffset ?? 0) + Self.pageSize
        }
    }

    private static let pageSize = 20

    func updateActive<Result: Sendable>(
        _ transform: @Sendable (Workout?) throws -> (Workout, Result)
    ) throws -> Result {
        let model = try fetchActiveModel()
        let (updated, result) = try transform(model.map(WorkoutMapper.domain(from:)))

        let target: WorkoutModel
        if let model {
            guard model.id == updated.id else { throw WorkoutRepositoryError.activeWorkoutReplaced }
            target = model
        } else {
            guard updated.isInProgress else { throw WorkoutRepositoryError.newWorkoutNotInProgress }
            target = WorkoutModel(id: updated.id)
            modelContext.insert(target)
        }
        WorkoutMapper.apply(updated, to: target, in: modelContext, now: Date())
        try modelContext.saveOrRollback()
        return result
    }

    private func fetchActiveModel() throws -> WorkoutModel? {
        let inProgress = Self.inProgress
        var descriptor = FetchDescriptor<WorkoutModel>(
            predicate: #Predicate { $0.statusRaw == inProgress },
            sortBy: [SortDescriptor(\.startedAt, order: .reverse)]
        )
        descriptor.fetchLimit = 1
        return try modelContext.fetch(descriptor).first
    }
}
