import Foundation
import SwiftData

// 設計書 7.6。ルーティンの並び順が利用者の分割法になる（docs/DEVELOPMENT.md Phase 2）。

@Model
final class RoutineModel {
    var id: UUID = UUID()
    var name: String = ""
    var targetMusclesRaw: [String] = []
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
    // nil は「種目マスタの既定の休憩時間を使う」。
    var restSeconds: Int?
    var sortOrder: Int = 0
    var routine: RoutineModel?

    init(id: UUID) {
        self.id = id
    }
}

/// 分割法を回す順番の1枠（スキーマ V2、Issue #27）。同じメニューを何度でも置けるよう、メニューとは別に持つ。
/// メニューを消しても枠が残らないよう、消すときにリポジトリで一緒に消す。
@Model
final class SplitSlotModel {
    var id: UUID = UUID()
    var routineID: UUID = UUID()
    var sortOrder: Int = 0

    init(id: UUID, routineID: UUID, sortOrder: Int) {
        self.id = id
        self.routineID = routineID
        self.sortOrder = sortOrder
    }
}
