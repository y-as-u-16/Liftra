import Foundation
import Testing
@testable import Liftra

struct TrainingCalendarTests {
    private let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Tokyo")!
        calendar.firstWeekday = 1
        return calendar
    }()

    private func date(_ year: Int, _ month: Int, _ day: Int, hour: Int = 18) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour))!
    }

    private func workout(on date: Date) -> Workout {
        Workout.fixture(startedAt: date, finished: true)
    }

    @Test func 月のトレーニングを日ごとにまとめる() throws {
        let workouts = [
            workout(on: date(2026, 11, 2)),
            workout(on: date(2026, 11, 2, hour: 7)),
            workout(on: date(2026, 11, 20)),
            workout(on: date(2026, 10, 31)),
        ]

        let month = TrainingMonth.make(containing: date(2026, 11, 15), workouts: workouts, calendar: calendar)

        #expect(month.workoutCount == 3)
        #expect(month.trainingDayCount == 2)
        let second = month.workouts(on: date(2026, 11, 2))
        #expect(second.count == 2)
        #expect(second.first?.startedAt == date(2026, 11, 2, hour: 7))
        #expect(month.workouts(on: date(2026, 11, 3)).isEmpty)
    }

    @Test func 月のマスは週の初日から並び前後の空白を含む() {
        let month = TrainingMonth.make(containing: date(2026, 11, 15), workouts: [], calendar: calendar)

        #expect(month.leadingBlankDays == 0)
        #expect(month.days.count == 30)
        #expect(month.days.first == date(2026, 11, 1, hour: 0))

        var mondayFirst = calendar
        mondayFirst.firstWeekday = 2
        let shifted = TrainingMonth.make(containing: date(2026, 11, 15), workouts: [], calendar: mondayFirst)
        #expect(shifted.leadingBlankDays == 6)
    }

    @Test func 日付をまたいだトレーニングは開始した日に数える() {
        let lateNight = workout(on: date(2026, 11, 2, hour: 23))

        let month = TrainingMonth.make(containing: date(2026, 11, 2), workouts: [lateNight], calendar: calendar)

        #expect(month.workouts(on: date(2026, 11, 2)).count == 1)
    }

    @Test func 期間の始まりは今日から遡った日付になり全期間は無制限() {
        let now = date(2026, 12, 3)

        #expect(AnalyticsPeriod.oneMonth.startDate(now: now, calendar: calendar) == date(2026, 11, 3, hour: 0))
        #expect(AnalyticsPeriod.oneYear.startDate(now: now, calendar: calendar) == date(2025, 12, 3, hour: 0))
        #expect(AnalyticsPeriod.all.startDate(now: now, calendar: calendar) == nil)
    }
}
