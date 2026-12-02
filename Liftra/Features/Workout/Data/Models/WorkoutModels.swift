import Foundation
import SwiftData

// 設計書 7.3〜7.5。CloudKit 同期（設計書 13.2）に備え、unique 制約を付けず、
// 全属性に既定値を置き、関連は Optional にする（ARCHITECTURE.md #8）。

@Model
final class WorkoutModel {
    var id: UUID = UUID()
    var name: String = ""
    var startedAt: Date = Date()
    var finishedAt: Date?
    var statusRaw: String = WorkoutStatus.inProgress.rawValue
    var activeExerciseID: UUID?
    var routineID: UUID?
    var restExerciseID: UUID?
    var restStartedAt: Date?
    var restEndsAt: Date?
    var note: String?
    var createdAt: Date = Date()
    var updatedAt: Date = Date()

    @Relationship(deleteRule: .cascade, inverse: \WorkoutExerciseModel.workout)
    var exercises: [WorkoutExerciseModel]? = []

    init(id: UUID) {
        self.id = id
    }
}

@Model
final class WorkoutExerciseModel {
    var id: UUID = UUID()
    var exerciseID: UUID = UUID()
    var exerciseNameSnapshot: String = ""
    var sortOrder: Int = 0
    var restSeconds: Int = Workout.defaultRestSeconds
    var note: String?
    var workout: WorkoutModel?

    @Relationship(deleteRule: .cascade, inverse: \WorkoutSetModel.workoutExercise)
    var sets: [WorkoutSetModel]? = []

    init(id: UUID) {
        self.id = id
    }
}

@Model
final class WorkoutSetModel {
    var id: UUID = UUID()
    var sortOrder: Int = 0
    var weightKg: Double?
    var reps: Int?
    var durationSeconds: Int?
    var setTypeRaw: String = SetType.normal.rawValue
    var completedAt: Date?
    var sourceRaw: String = RecordSource.manual.rawValue
    var createdAt: Date = Date()
    var updatedAt: Date = Date()
    var workoutExercise: WorkoutExerciseModel?

    init(id: UUID) {
        self.id = id
    }
}
