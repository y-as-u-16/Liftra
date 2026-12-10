import Foundation

extension Set where Element == PersonalRecordKind {
    /// 一番伝わりやすい1つだけを出す。重量 > 推定1RM > 回数の順。
    var badgeTitle: LocalizedStringResource? {
        if contains(.maxWeight) { return "PR Weight" }
        if contains(.estimatedOneRepMax) { return "PR 1RM" }
        if contains(.repsAtWeight) { return "PR Reps" }
        if contains(.setVolume) { return "PR Volume" }
        return nil
    }
}
