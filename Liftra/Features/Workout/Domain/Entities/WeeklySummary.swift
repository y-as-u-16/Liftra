import Foundation

/// ホーム画面の「今週 2 / 3 回」と曜日ごとの実施状況（設計書 3.2）。
struct WeeklySummary: Equatable, Sendable {
    static let defaultGoal = 3
    static let goalRange: ClosedRange<Int> = 1...7

    let workoutCount: Int
    let goal: Int
    /// 週の初日から並べた曜日（Calendar の weekday 番号。日曜 = 1）。
    let weekdays: [Int]
    let trainedWeekdays: Set<Int>

    static func make(
        finishedWorkouts: [Workout],
        goal: Int = defaultGoal,
        now: Date,
        calendar: Calendar
    ) -> WeeklySummary {
        let weekdays = (0..<7).map { (calendar.firstWeekday - 1 + $0) % 7 + 1 }
        guard let week = calendar.dateInterval(of: .weekOfYear, for: now) else {
            return WeeklySummary(workoutCount: 0, goal: goal, weekdays: weekdays, trainedWeekdays: [])
        }

        let thisWeek = finishedWorkouts.filter { $0.status == .completed && week.contains($0.startedAt) }
        return WeeklySummary(
            workoutCount: thisWeek.count,
            goal: goal,
            weekdays: weekdays,
            trainedWeekdays: Set(thisWeek.map { calendar.component(.weekday, from: $0.startedAt) })
        )
    }
}
