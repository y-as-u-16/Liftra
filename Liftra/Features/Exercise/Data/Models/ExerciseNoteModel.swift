import Foundation
import SwiftData

/// 種目ごとのメモ（Issue #46）。ExerciseModel に項目を足すと、同じ型を指す V1/V2 の形まで変わり
/// 既存のストアを開けなくなるため、別のモデルにして V3 で足す。
/// CloudKit に備えて unique を付けないので、1種目に複数行あっても新しい方を使う。
@Model
final class ExerciseNoteModel {
    var exerciseID: UUID = UUID()
    var text: String = ""
    var updatedAt: Date = Date.distantPast

    init(exerciseID: UUID, text: String, updatedAt: Date) {
        self.exerciseID = exerciseID
        self.text = text
        self.updatedAt = updatedAt
    }
}
