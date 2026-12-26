import Foundation

enum WorkoutFormat {
    static func durationText(_ seconds: TimeInterval) -> String {
        Duration.seconds(seconds).formatted(.units(allowed: [.hours, .minutes], width: .abbreviated))
    }

    /// 一覧の1行には所要時間を出さない（#50）。時間は詳細と集計で見る。
    static func summary(_ workout: Workout) -> LocalizedStringResource {
        "\(workout.completedSetCount) sets"
    }

    /// 一覧の行で何をした日か分かるよう、記録した種目を先頭の2つと残りの数で出す（Issue #80）。
    static func exerciseNames(_ workout: Workout) -> LocalizedStringResource? {
        let names = workout.exercises
            .sorted { $0.sortOrder < $1.sortOrder }
            .filter { !$0.completedSets.isEmpty }
            .map(\.exerciseName)
        switch names.count {
        case 0: return nil
        case 1: return "\(names[0])"
        case 2: return "\(names[0]), \(names[1])"
        default: return "\(names[0]), \(names[1]) +\(names.count - 2) more"
        }
    }

    static func weight(_ kg: Double) -> String {
        kg.formatted(.number.precision(.fractionLength(0...2)))
    }

    /// 推定 1RM は計算値なので、2桁まで出すと実際以上に正確に見える。
    static func estimate(_ kg: Double) -> String {
        kg.formatted(.number.precision(.fractionLength(0...1)))
    }

    /// 総重量は桁が大きくなるので、10 t 以上は t で表す。
    static func volume(_ kg: Double) -> (value: String, unit: String) {
        guard kg >= 10_000 else { return (kg.formatted(.number.precision(.fractionLength(0))), "kg") }
        return ((kg / 1000).formatted(.number.precision(.fractionLength(1))), "t")
    }

    static func shortDate(_ date: Date) -> String {
        date.formatted(.dateTime.month(.abbreviated).day())
    }
}

extension OneRepMaxComparison {
    /// 同じ数字が並んでいるのに伸びたと言わないよう、画面に出す文字が違うときだけ伸びたとみなす。
    var isImproved: Bool {
        guard let previousKg, let currentKg else { return false }
        return currentKg > previousKg && WorkoutFormat.estimate(currentKg) != WorkoutFormat.estimate(previousKg)
    }
}
