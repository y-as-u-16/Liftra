import Foundation

/// 対象種目の、直近に完了したトレーニングでの記録（設計書 8.2）。入力欄の自動入力に使う。
struct PreviousRecord: Equatable, Sendable {
    let workoutDate: Date
    let sets: [WorkoutSet]
    let note: String?

    init?(workout: Workout, exerciseID: UUID) {
        let exercises = workout.exercises.filter { $0.exerciseID == exerciseID }
        let sets = exercises
            .flatMap(\.completedSets)
            .sorted { $0.sortOrder < $1.sortOrder }
        guard !sets.isEmpty else { return nil }
        workoutDate = workout.startedAt
        self.sets = sets
        note = exercises.lazy.compactMap(\.note).first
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

    /// 本番セットがすべて目標回数に届いていたら、最も重いセットに刻みを足した重量（Issue #45）。
    /// 目標回数が無ければ1セット目の回数を目標とみなす。後半で回数が落ちた日は上げない。
    /// ドロップセットは回数が落ちる前提なので、重さの引き継ぎと同じく通常・限界セットだけで判定する。
    func suggestedNextWeight(targetReps: Int?, stepKg: Double) -> Double? {
        let working = sets.filter(\.setType.carriesWeightForward)
        guard let target = targetReps ?? working.first?.reps, target > 0,
              !working.isEmpty, working.allSatisfy({ ($0.reps ?? 0) >= target }),
              let heaviest = working.compactMap(\.weightKg).max(), heaviest > 0 else { return nil }
        return min(heaviest + stepKg, SetInput.weightRange.upperBound)
    }
}
