import Foundation
import SwiftData

enum WorkoutRepositoryError: Error {
    /// transform が実施中とは別のトレーニングを返した。実施中を2件にしないための防御。
    case activeWorkoutReplaced
    /// 実施中が無いのに、実施中ではないトレーニングを新しく保存しようとした。
    case newWorkoutNotInProgress
    /// 完了済みの修正で、ID や状態を変えようとした。
    case completedWorkoutReplaced
}

// actor なので、Siri と画面からの書き込みは到着順に1件ずつ処理される（設計書 8.4）。
// インスタンスは AppDependencies で1つだけ作る（ARCHITECTURE.md「並行性」）。
@ModelActor
actor SwiftDataWorkoutRepository: WorkoutRepository {
    private static let inProgress = WorkoutStatus.inProgress.rawValue
    private static let completedRaw = WorkoutStatus.completed.rawValue

    func active() throws -> Workout? {
        try fetchActiveModel().map(domain(from:))
    }

    func recentCompleted(limit: Int) throws -> [Workout] {
        let completed = Self.completedRaw
        var descriptor = FetchDescriptor<WorkoutModel>(
            predicate: #Predicate { $0.statusRaw == completed },
            sortBy: [SortDescriptor(\.startedAt, order: .reverse)]
        )
        descriptor.fetchLimit = limit
        return try domains(from: modelContext.fetch(descriptor))
    }

    func completed(since date: Date) throws -> [Workout] {
        let completed = Self.completedRaw
        let descriptor = FetchDescriptor<WorkoutModel>(
            predicate: #Predicate { $0.statusRaw == completed && $0.startedAt >= date },
            sortBy: [SortDescriptor(\.startedAt, order: .reverse)]
        )
        return try domains(from: modelContext.fetch(descriptor))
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
            if let found { return try domain(from: found) }
            guard page.count == Self.pageSize else { return nil }
            descriptor.fetchOffset = (descriptor.fetchOffset ?? 0) + Self.pageSize
        }
    }

    private static let pageSize = 20

    func completed(in interval: DateInterval) throws -> [Workout] {
        let completed = Self.completedRaw
        let (start, end) = (interval.start, interval.end)
        let descriptor = FetchDescriptor<WorkoutModel>(
            predicate: #Predicate { $0.statusRaw == completed && $0.startedAt >= start && $0.startedAt < end },
            sortBy: [SortDescriptor(\.startedAt)]
        )
        return try domains(from: modelContext.fetch(descriptor))
    }

    func workout(id: UUID) throws -> Workout? {
        try fetchModel(id: id).map(domain(from:))
    }

    func updateCompleted(id: UUID, _ transform: @Sendable (Workout) throws -> Workout) throws -> Bool {
        guard let model = try fetchModel(id: id), model.statusRaw == Self.completedRaw else { return false }
        let updated = try transform(domain(from: model))
        guard updated.id == id, updated.status == .completed else {
            throw WorkoutRepositoryError.completedWorkoutReplaced
        }
        try save(updated, to: model)
        return true
    }

    func deleteCompleted(id: UUID) throws -> Bool {
        guard let model = try fetchModel(id: id), model.statusRaw == Self.completedRaw else { return false }
        try fetchBreakModels(of: id).forEach(modelContext.delete)
        modelContext.delete(model)
        try modelContext.saveOrRollback()
        return true
    }

    func resumeCompleted(id: UUID, _ transform: @Sendable (Workout) throws -> Workout) throws -> Workout {
        guard try fetchActiveModel() == nil else { throw WorkoutError.anotherWorkoutInProgress }
        guard let model = try fetchModel(id: id), model.statusRaw == Self.completedRaw else {
            throw WorkoutError.workoutNotFound
        }
        let updated = try transform(domain(from: model))
        guard updated.id == id, updated.isInProgress else { throw WorkoutRepositoryError.activeWorkoutReplaced }
        try save(updated, to: model)
        return updated
    }

    private func fetchModel(id: UUID) throws -> WorkoutModel? {
        var descriptor = FetchDescriptor<WorkoutModel>(predicate: #Predicate { $0.id == id })
        descriptor.fetchLimit = 1
        return try modelContext.fetch(descriptor).first
    }

    func updateActive<Result: Sendable>(
        _ transform: @Sendable (Workout?) throws -> (Workout, Result)
    ) throws -> Result {
        let model = try fetchActiveModel()
        let (updated, result) = try transform(model.map(domain(from:)))

        let target: WorkoutModel
        if let model {
            guard model.id == updated.id else { throw WorkoutRepositoryError.activeWorkoutReplaced }
            target = model
        } else {
            guard updated.isInProgress else { throw WorkoutRepositoryError.newWorkoutNotInProgress }
            target = WorkoutModel(id: updated.id)
            modelContext.insert(target)
        }
        try save(updated, to: target)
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

    private func save(_ workout: Workout, to model: WorkoutModel) throws {
        // 読み込みに失敗したとき、書きかけの変更を残さないよう先に読む。
        let saved = try fetchBreakModels(of: workout.id)
        WorkoutMapper.apply(workout, to: model, in: modelContext, now: Date())
        if saved.map(\.interval) != workout.breaks {
            saved.forEach(modelContext.delete)
            workout.breaks.forEach { modelContext.insert(WorkoutBreakModel(workoutID: workout.id, interval: $0)) }
        }
        try modelContext.saveOrRollback()
    }

    private func domain(from model: WorkoutModel) throws -> Workout {
        WorkoutMapper.domain(from: model, breaks: try fetchBreakModels(of: model.id).map(\.interval))
    }

    private func domains(from models: [WorkoutModel]) throws -> [Workout] {
        // 続きから記録した分しか無く件数が少ないため、1件ずつ探さずまとめて読む。
        let all = try modelContext.fetch(FetchDescriptor<WorkoutBreakModel>(sortBy: [SortDescriptor(\.startedAt)]))
        let byWorkout = Dictionary(grouping: all, by: \.workoutID)
        return models.map { WorkoutMapper.domain(from: $0, breaks: (byWorkout[$0.id] ?? []).map(\.interval)) }
    }

    private func fetchBreakModels(of workoutID: UUID) throws -> [WorkoutBreakModel] {
        try modelContext.fetch(FetchDescriptor(
            predicate: #Predicate { $0.workoutID == workoutID },
            sortBy: [SortDescriptor(\.startedAt)]
        ))
    }
}
