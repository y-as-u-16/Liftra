import Foundation
import Testing
@testable import Liftra

/// 専門家レビューを受けた集計の定義（docs/ui-spec-phase4.md 4章）。
struct TrainingRulesTests {
    private let day: TimeInterval = 86_400

    private func workout(
        daysLater days: Double,
        _ sets: [(Double, Int)],
        exercise: Exercise = .benchPress
    ) -> Workout {
        Workout.fixture(
            startedAt: FixedClock.date.addingTimeInterval(days * day),
            plan: [(exercise, sets)],
            finished: true
        )
    }

    // MARK: ドロップセット

    @Test func ドロップセットはボリュームに入れるがセット数には数えない() {
        let today = workout(daysLater: 0, [(80, 5), (60, 8)])
            .settingSetType(.dropSet, exercise: Exercise.benchPress.id, setIndex: 1)

        #expect(today.workingSetCount == 1)
        #expect(today.workingVolumeKg == Double(80 * 5 + 60 * 8))
    }

    @Test func 部位別とよく行う種目のセット数にもドロップセットを数えない() {
        let today = workout(daysLater: 0, [(80, 5), (60, 8)])
            .settingSetType(.dropSet, exercise: Exercise.benchPress.id, setIndex: 1)

        let summary = TrainingSummary.make(workouts: [today]) { _ in .chest }

        #expect(summary.workingSetCount == 1)
        #expect(summary.setsByMuscleGroup == [.chest: 1])
        #expect(ExerciseProgress.mostTrained(in: [today]).first?.workingSetCount == 1)
        #expect(ExerciseProgress.points(for: Exercise.benchPress.id, in: [today]).first?.workingSetCount == 1)
    }

    @Test func ドロップセットだけの種目はよく行う種目に出さない() {
        let today = workout(daysLater: 0, [(60, 8)])
            .settingSetType(.dropSet, exercise: Exercise.benchPress.id, setIndex: 0)

        #expect(ExerciseProgress.mostTrained(in: [today]).isEmpty)
    }

    // MARK: 自重種目・回数だけの種目

    @Test func 自重種目は加重の重さを自己ベストの重量や推定1RMに使わない() throws {
        let pullUp = Exercise.fixture(ja: "懸垂", muscleGroup: .back)
        let earlier = workout(daysLater: 0, [(10, 5)], exercise: pullUp)
        let today = workout(daysLater: 3, [(15, 5), (10, 8)], exercise: pullUp)

        let marks = PersonalRecords.marks(for: today, history: [earlier, today]) { $0 == pullUp.id }
        let sets = try #require(today.exercises.first?.sets)

        #expect(marks[sets[0].id] == nil)
        #expect(marks[sets[1].id] == [.repsAtWeight])
        let records = PersonalRecords.make(from: [earlier, today]) { $0 == pullUp.id }
        #expect(records[pullUp.id]?.maxWeightKg == nil)
        #expect(records[pullUp.id]?.maxEstimatedOneRepMaxKg == nil)
    }

    @Test func 重量0の回数だけのセットも同じ重さでの最多回数として更新できる() throws {
        let pushUp = Exercise.fixture(ja: "腕立て伏せ", muscleGroup: .chest)
        let earlier = workout(daysLater: 0, [(0, 20)], exercise: pushUp)
        let today = workout(daysLater: 2, [(0, 25)], exercise: pushUp)

        let marks = PersonalRecords.marks(for: today, history: [earlier, today])
        let set = try #require(today.exercises.first?.sets.first)

        #expect(marks[set.id] == [.repsAtWeight])
    }

    @Test func 成長の点は1セットの最大回数を持つ() {
        let pushUp = Exercise.fixture(ja: "腕立て伏せ", muscleGroup: .chest)
        let today = workout(daysLater: 0, [(0, 20), (0, 25), (0, 18)], exercise: pushUp)

        let point = ExerciseProgress.points(for: pushUp.id, in: [today]).first

        #expect(point?.maxReps == 25)
        #expect(point?.maxWeightKg == nil)
        #expect(point?.bestEstimatedOneRepMaxKg == nil)
    }

    // MARK: 自己ベストの履歴

    @Test func 自己ベストの更新は新しい順にトレーニングと種目ごとにまとまる() throws {
        let first = workout(daysLater: 0, [(70, 5)])
        let second = workout(daysLater: 3, [(72.5, 5), (75, 5)])
        let third = workout(daysLater: 6, [(60, 5)])

        let events = PersonalRecords.events(in: [third, first, second])

        #expect(events.count == 1)
        let event = try #require(events.first)
        #expect(event.workoutID == second.id)
        #expect(event.exerciseID == Exercise.benchPress.id)
        #expect(event.weightKg == 75)
        #expect(event.reps == 5)
        #expect(event.kinds.contains(.maxWeight))
    }

    @Test func 最後に自己ベストを更新した日を種目ごとに返す() {
        let first = workout(daysLater: 0, [(70, 5)])
        let second = workout(daysLater: 3, [(75, 5)])
        let third = workout(daysLater: 6, [(60, 5)])

        let events = PersonalRecords.events(in: [first, second, third])

        #expect(PersonalRecords.lastRecordDate(of: Exercise.benchPress.id, in: events) == second.startedAt)
        #expect(PersonalRecords.lastRecordDate(of: Exercise.squat.id, in: events) == nil)
    }

    // MARK: 週

    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Tokyo")!
        calendar.firstWeekday = 2
        return calendar
    }

    /// 2026-11-30（月）0:00 JST。
    private var monday: Date {
        calendar.date(from: DateComponents(year: 2026, month: 11, day: 30))!
    }

    private func date(weeksAgo weeks: Int, dayOffset: Int = 2) -> Date {
        monday.addingTimeInterval(Double(-weeks * 7 + dayOffset) * day + 3_600 * 19)
    }

    @Test func 連続週は週に1回以上の週が続く数で今週が0回でも途切れない() {
        let now = monday.addingTimeInterval(day * 1)
        let dates = [date(weeksAgo: 1), date(weeksAgo: 2), date(weeksAgo: 2, dayOffset: 4), date(weeksAgo: 3)]

        #expect(TrainingWeeks.consecutiveWeeks(of: dates, now: now, calendar: calendar) == 3)
    }

    @Test func 今週やっていれば今週から数える() {
        let now = monday.addingTimeInterval(day * 3)
        let dates = [date(weeksAgo: 0), date(weeksAgo: 1)]

        #expect(TrainingWeeks.consecutiveWeeks(of: dates, now: now, calendar: calendar) == 2)
    }

    @Test func 先週も今週もやっていなければ連続は0() {
        let now = monday.addingTimeInterval(day * 3)
        let dates = [date(weeksAgo: 2), date(weeksAgo: 3)]

        #expect(TrainingWeeks.consecutiveWeeks(of: dates, now: now, calendar: calendar) == 0)
    }

    @Test func 週ごとの回数は回数0の週も含めて古い順に並ぶ() {
        let now = monday.addingTimeInterval(day * 3)
        let dates = [date(weeksAgo: 0), date(weeksAgo: 2), date(weeksAgo: 2, dayOffset: 5)]

        let weeks = TrainingWeeks.counts(of: dates, from: date(weeksAgo: 3), to: now, calendar: calendar)

        #expect(weeks.map(\.count) == [0, 2, 0, 1])
        #expect(weeks.last?.start == monday)
    }

    @Test func 期間の週数は端数を切り上げて最低1() {
        #expect(TrainingWeeks.weekCount(from: monday, to: monday.addingTimeInterval(day * 15), calendar: calendar) == 3)
        #expect(TrainingWeeks.weekCount(from: monday, to: monday, calendar: calendar) == 1)
    }
}
