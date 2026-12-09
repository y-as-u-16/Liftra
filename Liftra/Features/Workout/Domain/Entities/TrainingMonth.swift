import Foundation

/// 履歴カレンダーの1か月分。トレーニングは開始した日に数える。
struct TrainingMonth: Equatable, Sendable {
    let interval: DateInterval
    /// その月の各日の 0 時。
    let days: [Date]
    /// 1日より前に入る空白のマス数。週の初日は Calendar に従う。
    let leadingBlankDays: Int
    private let workoutsByDay: [Date: [Workout]]
    private let calendar: Calendar

    var workoutCount: Int {
        workoutsByDay.values.reduce(0) { $0 + $1.count }
    }

    var trainingDayCount: Int {
        workoutsByDay.count
    }

    func workouts(on date: Date) -> [Workout] {
        workoutsByDay[calendar.startOfDay(for: date)] ?? []
    }

    static func make(containing date: Date, workouts: [Workout], calendar: Calendar) -> TrainingMonth {
        let interval = calendar.dateInterval(of: .month, for: date)
            ?? DateInterval(start: calendar.startOfDay(for: date), duration: 0)
        let dayCount = calendar.range(of: .day, in: .month, for: date)?.count ?? 0
        let days = (0..<dayCount).compactMap {
            calendar.date(byAdding: .day, value: $0, to: interval.start)
        }
        let weekday = calendar.component(.weekday, from: interval.start)
        let inMonth = workouts
            .filter { $0.status == .completed && interval.contains($0.startedAt) }
            .sorted { $0.startedAt < $1.startedAt }
        return TrainingMonth(
            interval: interval,
            days: days,
            leadingBlankDays: (weekday - calendar.firstWeekday + 7) % 7,
            workoutsByDay: Dictionary(grouping: inMonth) { calendar.startOfDay(for: $0.startedAt) },
            calendar: calendar
        )
    }
}

/// 分析画面の期間（設計書 3.5）。
enum AnalyticsPeriod: String, CaseIterable, Sendable {
    case oneMonth
    case threeMonths
    case sixMonths
    case oneYear
    case all

    /// 全期間なら nil。
    var months: Int? {
        switch self {
        case .oneMonth: 1
        case .threeMonths: 3
        case .sixMonths: 6
        case .oneYear: 12
        case .all: nil
        }
    }

    /// 期間の始まり。全期間なら nil。
    func startDate(now: Date, calendar: Calendar) -> Date? {
        months.flatMap { calendar.date(byAdding: .month, value: -$0, to: calendar.startOfDay(for: now)) }
    }

    /// 合計を比べる前の期間の始まり。前の期間は startDate の直前までで、全期間には無い。
    func previousStartDate(now: Date, calendar: Calendar) -> Date? {
        guard let months, let start = startDate(now: now, calendar: calendar) else { return nil }
        return calendar.date(byAdding: .month, value: -months, to: start)
    }
}
