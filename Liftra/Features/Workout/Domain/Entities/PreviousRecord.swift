import Foundation

/// 対象種目の、直近に完了したトレーニングでの記録（設計書 8.2）。入力欄の自動入力に使う。
struct PreviousRecord: Equatable, Sendable {
    let workoutDate: Date
    let sets: [WorkoutSet]

    init?(workout: Workout, exerciseID: UUID) {
        let sets = workout.exercises
            .filter { $0.exerciseID == exerciseID }
            .flatMap(\.completedSets)
            .sorted { $0.sortOrder < $1.sortOrder }
        guard !sets.isEmpty else { return nil }
        workoutDate = workout.startedAt
        self.sets = sets
    }

    /// 同じ種類の n 番目（0 始まり）のセット。ウォームアップはウォームアップ同士、それ以外は本番同士で数える。
    /// 通し番号で突き合わせると、前回だけウォームアップを組んだ日に本番の予定がウォームアップの重さになる。
    /// 前回より多くセットを組んだら、同じ種類の最後のセットを使う。
    func matchingSet(type: SetType, ordinal: Int) -> WorkoutSet? {
        let isWarmup = type == .warmup
        let candidates = sets.filter { ($0.setType == .warmup) == isWarmup }
        guard ordinal >= 0, let last = candidates.last else { return nil }
        return ordinal < candidates.count ? candidates[ordinal] : last
    }
}
