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

    var estimatedOneRepMaxKg: Double? {
        guard let weightKg, let reps else { return nil }
        return StrengthMetrics.estimatedOneRepMax(weightKg: weightKg, reps: reps)
    }
}

extension WorkoutExercise {
    /// 記録した順に並べた集計対象のセット。
    var workingSets: [WorkoutSet] {
        sets.filter(\.isWorkingSet).sorted(by: WorkoutSet.recordedOrder)
    }

    var workingSetCount: Int {
        sets.filter(\.countsAsSet).count
    }
}

extension Workout {
    var workingSetCount: Int {
        exercises.reduce(0) { $0 + $1.workingSetCount }
    }

    var workingVolumeKg: Double {
        exercises.reduce(0) { total, exercise in
            total + exercise.workingSets.reduce(0) { $0 + ($1.volumeKg ?? 0) }
        }
    }
}

extension WorkoutSet {
    /// 完了日時の順。同時刻なら並び順で決め、結果を一意にする。
    static func recordedOrder(_ lhs: WorkoutSet, _ rhs: WorkoutSet) -> Bool {
        switch (lhs.completedAt, rhs.completedAt) {
        case let (left?, right?) where left != right:
            return left < right
        default:
            return lhs.sortOrder < rhs.sortOrder
        }
    }
}
