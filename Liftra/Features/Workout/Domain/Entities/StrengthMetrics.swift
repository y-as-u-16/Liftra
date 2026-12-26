import Foundation

enum StrengthMetrics {
    /// Epley 式は高回数で過大に出て、軽い重量の高回数セットが自己ベストになってしまうため上限を設ける。
    static let maxRepsForEstimate = 12

    /// Epley 式。1回のときは式を使わず実際の重量を返す（設計書 3.5）。
    static func estimatedOneRepMax(weightKg: Double, reps: Int) -> Double? {
        guard weightKg > 0, (1...maxRepsForEstimate).contains(reps) else { return nil }
        if reps == 1 { return weightKg }
        return weightKg * (1 + Double(reps) / 30)
    }
}

extension WorkoutSet {
    /// 集計の対象。未完了の予定セットとウォームアップは除く（設計書 3.5・8.3）。
    var isWorkingSet: Bool {
        completedAt != nil && setType != .warmup
    }

    /// セット数に数えるか。ドロップセットは直前のセットの続きとみなし、ボリュームにだけ入れる。
    var countsAsSet: Bool {
        isWorkingSet && setType != .dropSet
    }

    var volumeKg: Double? {
        guard let weightKg, let reps else { return nil }
        return weightKg * Double(reps)
    }

    /// 総重量に足す重さ。補助の重さは挙げた重さではなく、体重が分からないと実際の負荷も出せないため足さない（#135）。
    func countedVolumeKg(_ weightMeaning: WeightMeaning) -> Double {
        weightMeaning == .assistance ? 0 : volumeKg ?? 0
    }

    var estimatedOneRepMaxKg: Double? {
        guard let weightKg, let reps else { return nil }
        return StrengthMetrics.estimatedOneRepMax(weightKg: weightKg, reps: reps)
    }
}

extension WorkoutExercise {
    /// 集計対象のセット。
    var workingSets: [WorkoutSet] {
        completedSets.filter(\.isWorkingSet)
    }

    var workingSetCount: Int {
        sets.filter(\.countsAsSet).count
    }
}

extension Workout {
    var workingSetCount: Int {
        exercises.reduce(0) { $0 + $1.workingSetCount }
    }

    func workingVolumeKg(weightMeaning: (UUID) -> WeightMeaning) -> Double {
        exercises.reduce(0) { total, exercise in
            let meaning = weightMeaning(exercise.exerciseID)
            return total + exercise.workingSets.reduce(0) { $0 + $1.countedVolumeKg(meaning) }
        }
    }
}

/// 記録画面で見比べる、同じ順番のセットの推定1RM（Issue #149）。計算できない側は nil。
/// 同じ数字が並んでいるのに伸びたと言わないよう、画面に出す小数1桁に丸めた値を持つ。
struct OneRepMaxComparison: Equatable, Sendable {
    let previousKg: Double?
    let currentKg: Double?

    init(previous: WorkoutSet?, weightKg: Double?, reps: Int?) {
        previousKg = previous?.estimatedOneRepMaxKg.map(Self.rounded)
        currentKg = weightKg.flatMap { weight in
            reps.flatMap { StrengthMetrics.estimatedOneRepMax(weightKg: weight, reps: $0) }
        }.map(Self.rounded)
    }

    var isImproved: Bool {
        guard let previousKg, let currentKg else { return false }
        return currentKg > previousKg
    }

    /// ほかの画面の表示（formatted の既定）と同じく、端数がちょうど真ん中なら偶数に寄せる。
    private static func rounded(_ kg: Double) -> Double {
        (kg * 10).rounded(.toNearestOrEven) / 10
    }
}
