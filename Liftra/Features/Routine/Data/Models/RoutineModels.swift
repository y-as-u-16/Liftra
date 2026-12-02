import Foundation
import SwiftData

// 設計書 7.6。画面と UseCase は Phase 2 で作るが、後からのスキーマ移行を避けるため
// 保存の形だけ先に V1 に含めておく。

@Model
final class RoutineModel {
    var id: UUID = UUID()
    var name: String = ""
    var sortOrder: Int = 0
    var createdAt: Date = Date()
    var updatedAt: Date = Date()

    @Relationship(deleteRule: .cascade, inverse: \RoutineExerciseModel.routine)
    var exercises: [RoutineExerciseModel]? = []

    init(id: UUID) {
        self.id = id
    }
}

@Model
final class RoutineExerciseModel {
    var id: UUID = UUID()
    var exerciseID: UUID = UUID()
    var setCount: Int = 3
    var targetWeightKg: Double?
    var targetReps: Int?
    var restSeconds: Int = Workout.defaultRestSeconds
    var sortOrder: Int = 0
    var routine: RoutineModel?

    init(id: UUID) {
        self.id = id
    }
}
