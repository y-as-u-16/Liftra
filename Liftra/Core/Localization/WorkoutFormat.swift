import Foundation

enum WorkoutFormat {
    static func durationText(_ seconds: TimeInterval) -> String {
        Duration.seconds(seconds).formatted(.units(allowed: [.hours, .minutes], width: .abbreviated))
    }

    static func summary(_ workout: Workout, now: Date = Date()) -> LocalizedStringResource {
        "\(workout.completedSetCount) sets · \(durationText(workout.duration(until: now)))"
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
