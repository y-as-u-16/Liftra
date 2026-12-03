import Foundation

/// 週単位の集計。週の区切りは Calendar の firstWeekday に従い、ホーム・履歴・分析で共有する。
enum TrainingWeeks {
    struct Week: Equatable, Sendable {
        let start: Date
        let count: Int
    }

    static func start(of date: Date, calendar: Calendar) -> Date {
        calendar.dateInterval(of: .weekOfYear, for: date)?.start ?? calendar.startOfDay(for: date)
    }

    /// 1回以上トレーニングした週が、今週（今週が0回なら先週）から何週続いているか。
    /// 今週はまだ途中なので、0回でも途切れにしない。
    static func consecutiveWeeks(of dates: [Date], now: Date, calendar: Calendar) -> Int {
        let trainedWeeks = Set(dates.map { start(of: $0, calendar: calendar) })
        var week = start(of: now, calendar: calendar)
        if !trainedWeeks.contains(week) {
            week = previousWeek(of: week, calendar: calendar)
        }
        var streak = 0
        while trainedWeeks.contains(week) {
            streak += 1
            week = previousWeek(of: week, calendar: calendar)
        }
        return streak
    }

    /// from を含む週から now を含む週までの、週ごとの回数（0回の週も含む）。
    static func counts(of dates: [Date], from: Date, to now: Date, calendar: Calendar) -> [Week] {
        let counts = Dictionary(grouping: dates) { start(of: $0, calendar: calendar) }.mapValues(\.count)
        let last = start(of: now, calendar: calendar)
        var week = start(of: from, calendar: calendar)
        var weeks: [Week] = []
        while week <= last {
            weeks.append(Week(start: week, count: counts[week] ?? 0))
            guard let next = calendar.date(byAdding: .weekOfYear, value: 1, to: week) else { break }
            week = next
        }
        return weeks
    }

    /// 期間の週数。週平均の分母に使うので、端数は切り上げて最低1にする。
    static func weekCount(from: Date, to: Date, calendar: Calendar) -> Int {
        let days = calendar.dateComponents([.day], from: calendar.startOfDay(for: from), to: calendar.startOfDay(for: to)).day ?? 0
        return max(1, Int((Double(days) / 7).rounded(.up)))
    }

    private static func previousWeek(of week: Date, calendar: Calendar) -> Date {
        calendar.date(byAdding: .weekOfYear, value: -1, to: week) ?? week
    }
}
