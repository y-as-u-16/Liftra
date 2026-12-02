import Foundation
import SwiftData

// Phase 0 では Workout / WorkoutExercise を持たず、セットを直接保存する（設計書 7 章の簡略版）。
// CloudKit 同期に備え、unique 制約を付けず全項目に既定値を置く。
@Model
final class WorkoutSetModel {
    var id: UUID = UUID()
    var exerciseID: UUID = UUID()
    var exerciseNameSnapshot: String = ""
    var weightKg: Double?
    var reps: Int?
    var sourceRaw: String = RecordSource.manual.rawValue
    var completedAt: Date?
    var createdAt: Date = Date()
    var updatedAt: Date = Date()

    init(set: WorkoutSet) {
        id = set.id
        exerciseID = set.exerciseID
        exerciseNameSnapshot = set.exerciseName
        weightKg = set.weightKg
        reps = set.reps
        sourceRaw = set.source.rawValue
        completedAt = set.completedAt
        createdAt = set.completedAt
        updatedAt = set.completedAt
    }

    var domain: WorkoutSet? {
        guard let weightKg, let reps, let completedAt else { return nil }
        return WorkoutSet(
            id: id,
            exerciseID: exerciseID,
            exerciseName: exerciseNameSnapshot,
            weightKg: weightKg,
            reps: reps,
            source: RecordSource(rawValue: sourceRaw) ?? .imported,
            completedAt: completedAt
        )
    }
}
