import Foundation
import Testing
@testable import Liftra

/// 分析の概観と種目ページで使う集計（Issue #84, #81）。
struct AnalyticsInsightsTests {
    private let day: TimeInterval = 86_400
    private let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Tokyo")!
        calendar.firstWeekday = 2
        return calendar
    }()

    private func workout(daysLater days: Double, _ plan: [(Exercise, [(Double, Int)])]) -> Workout {
        Workout.fixture(startedAt: FixedClock.date.addingTimeInterval(days * day), plan: plan, finished: true)
    }

    private func trained(_ exercise: Exercise, sets: Int) -> TrainedExercise {
        TrainedExercise(exerciseID: exercise.id, exerciseName: exercise.displayName(languageCode: "ja"), workingSetCount: sets)
    }

    private static let row = Exercise.fixture(ja: "ベントオーバーロウ", muscleGroup: .back)
    private static let curl = Exercise.fixture(ja: "アームカール", muscleGroup: .biceps)
    private static let press = Exercise.fixture(ja: "ショルダープレス", muscleGroup: .shoulders)

    // MARK: 主要種目

    @Test func 主要種目はピン留めが無ければBIG3を先にしてセット数の多い順に3つ選ぶ() {
        let trained = [trained(Self.row, sets: 30), trained(Self.curl, sets: 20), trained(.squat, sets: 10), trained(Self.press, sets: 5)]

        let keys = KeyExercises.select(trained: trained, pinned: [], primaryLifts: [Exercise.squat.id])

        #expect(keys == [Exercise.squat.id, Self.row.id, Self.curl.id])
    }

    @Test func ピン留めした種目を先に出し残りの枠をいつもの選び方で埋める() {
        let trained = [trained(Self.row, sets: 30), trained(Self.curl, sets: 20), trained(.squat, sets: 10), trained(Self.press, sets: 5)]

        let keys = KeyExercises.select(trained: trained, pinned: [Self.press.id, UUID()], primaryLifts: [Exercise.squat.id])

        #expect(keys == [Self.press.id, Exercise.squat.id, Self.row.id])
    }

    @Test func ピン留めが3つを超えたらピン留めだけを出す() {
        let trained = [trained(Self.row, sets: 30), trained(Self.curl, sets: 20), trained(.squat, sets: 10), trained(Self.press, sets: 5)]
        let pinned = [Self.press.id, Self.curl.id, Self.row.id, Exercise.squat.id]

        #expect(KeyExercises.select(trained: trained, pinned: pinned, primaryLifts: [Exercise.squat.id]) == pinned)
    }

    @Test func ピン留めは上限を超えると一番古いものを外す() {
        let ids = (0..<KeyExercises.pinLimit).map { _ in UUID() }
        let extra = UUID()

        let toggled = KeyExercises.togglingPin(extra, in: ids)

        #expect(toggled == Array(ids.dropFirst()) + [extra])
        #expect(KeyExercises.togglingPin(ids[1], in: ids) == [ids[0], ids[2], ids[3]])
    }

    @Test func ピン留めは空から付けて外すと空に戻る() {
        let id = UUID()
        let pinned = KeyExercises.togglingPin(id, in: [])

        #expect(pinned == [id])
        #expect(KeyExercises.togglingPin(id, in: pinned).isEmpty)
    }

    // MARK: 種目の推移

    @Test func 種目の推移は期間内の最初と最後の差を出し期間外の記録は最新値にだけ使う() {
        let all = ExerciseProgress.points(for: Exercise.benchPress.id, in: [
            workout(daysLater: 0, [(.benchPress, [(50, 10)])]),
            workout(daysLater: 30, [(.benchPress, [(60, 5)])]),
            workout(daysLater: 37, [(.benchPress, [(70, 5)])]),
        ])
        let start = FixedClock.date.addingTimeInterval(20 * day)

        let trend = ExerciseTrend.make(exerciseID: Exercise.benchPress.id, exerciseName: "ベンチプレス", points: all, from: start)

        #expect(trend.metric == .estimatedOneRepMax)
        #expect(trend.values.count == 2)
        let change = try? #require(trend.change)
        #expect(abs((change ?? 0) - 10 * (1 + 5.0 / 30)) < 0.0001)
        #expect(trend.latest == trend.values.last)
    }

    @Test func 期間内に1回しかなければ増減は出さず重量の無い種目は回数で見る() {
        let pullUp = Exercise.fixture(ja: "懸垂", muscleGroup: .back)
        let all = ExerciseProgress.points(for: pullUp.id, in: [workout(daysLater: 0, [(pullUp, [(0, 8)])])])

        let trend = ExerciseTrend.make(exerciseID: pullUp.id, exerciseName: "懸垂", points: all, from: FixedClock.date)

        #expect(trend.metric == .maxReps)
        #expect(trend.change == nil)
        #expect(trend.latest == 8)
    }

    @Test func 期間内に記録が無くても最新値は過去の記録から出す() {
        let all = ExerciseProgress.points(for: Exercise.benchPress.id, in: [workout(daysLater: 0, [(.benchPress, [(60, 1)])])])

        let trend = ExerciseTrend.make(exerciseID: Exercise.benchPress.id, exerciseName: "ベンチプレス", points: all, from: FixedClock.date.addingTimeInterval(day))

        #expect(trend.values.isEmpty)
        #expect(trend.latest == 60)
    }

    @Test func 推移の点は1セットあたりの平均回数を持つ() throws {
        let points = ExerciseProgress.points(for: Exercise.benchPress.id, in: [
            workout(daysLater: 0, [(.benchPress, [(60, 10), (60, 8), (60, 6)])]),
        ])

        let point = try #require(points.first)
        #expect(point.averageRepsPerSet == 8)
        #expect(point.sets.map(\.reps) == [10, 8, 6])
    }

    // MARK: 停滞

    @Test func 停滞は最後に自己ベストを更新した日からの週数で数える() {
        let workouts = [
            workout(daysLater: 0, [(.benchPress, [(60, 10)])]),
            workout(daysLater: 7, [(.benchPress, [(70, 5)])]),
            workout(daysLater: 28, [(.benchPress, [(60, 5)])]),
        ]
        let events = PersonalRecords.events(in: workouts)
        let now = FixedClock.date.addingTimeInterval(7 * day + 20 * day)

        let weeks = ExerciseStagnation.weeksSinceBest(of: Exercise.benchPress.id, workouts: workouts, events: events, now: now, calendar: calendar)

        #expect(weeks == 2)
    }

    @Test func 停滞の週数は7日たって初めて1週と数える() {
        let workouts = [workout(daysLater: 0, [(.benchPress, [(60, 10)])])]

        let sixDays = ExerciseStagnation.weeksSinceBest(of: Exercise.benchPress.id, workouts: workouts, events: [], now: FixedClock.date.addingTimeInterval(6 * day), calendar: calendar)
        let sevenDays = ExerciseStagnation.weeksSinceBest(of: Exercise.benchPress.id, workouts: workouts, events: [], now: FixedClock.date.addingTimeInterval(7 * day), calendar: calendar)

        #expect(sixDays == 0)
        #expect(sevenDays == 1)
    }

    @Test func 自己ベストの更新がまだ無ければ初めて行った日から数える() {
        let workouts = [workout(daysLater: 0, [(.benchPress, [(60, 10)])])]
        let now = FixedClock.date.addingTimeInterval(21 * day)

        let weeks = ExerciseStagnation.weeksSinceBest(of: Exercise.benchPress.id, workouts: workouts, events: [], now: now, calendar: calendar)

        #expect(weeks == 3)
        #expect(ExerciseStagnation.weeksSinceBest(of: UUID(), workouts: workouts, events: [], now: now, calendar: calendar) == nil)
    }

    // MARK: 自己ベスト

    @Test func 自己ベストは指標ごとに最初にその値に届いた日を持つ() throws {
        let points = ExerciseProgress.points(for: Exercise.benchPress.id, in: [
            workout(daysLater: 0, [(.benchPress, [(80, 1)])]),
            workout(daysLater: 7, [(.benchPress, [(70, 10)])]),
            workout(daysLater: 14, [(.benchPress, [(80, 1)])]),
        ])

        let bests = ExerciseBests.make(points: points)

        let top = try #require(bests.topWeight)
        #expect(top.value == 80)
        #expect(top.date == points[0].date)
        #expect(bests.estimatedOneRepMax?.date == points[1].date)
        #expect(bests.mostReps?.value == 10)
    }

    // MARK: 週の目標

    @Test func 週の目標の達成は途中の今週を目標に届くまで数えない() {
        let start = TrainingWeeks.start(of: FixedClock.date, calendar: calendar)
        let weeks = (0..<4).map { index in
            TrainingWeeks.Week(start: start.addingTimeInterval(Double(index) * 7 * day), count: [3, 1, 3, 2][index])
        }

        let achievement = WeeklyGoalAchievement.make(weeks: weeks, goal: 3, periodStart: start)

        #expect(achievement == WeeklyGoalAchievement(achieved: 2, total: 3))
        let reached = weeks.dropLast() + [TrainingWeeks.Week(start: weeks[3].start, count: 3)]
        #expect(WeeklyGoalAchievement.make(weeks: Array(reached), goal: 3, periodStart: start) == WeeklyGoalAchievement(achieved: 3, total: 4))
    }

    @Test func 期間が週の途中から始まるなら最初の週は目標に届いたときだけ数える() {
        let start = TrainingWeeks.start(of: FixedClock.date, calendar: calendar)
        let weeks = (0..<3).map { index in
            TrainingWeeks.Week(start: start.addingTimeInterval(Double(index) * 7 * day), count: [2, 3, 3][index])
        }
        let midweek = start.addingTimeInterval(3 * day)

        #expect(WeeklyGoalAchievement.make(weeks: weeks, goal: 3, periodStart: midweek) == WeeklyGoalAchievement(achieved: 2, total: 2))
        #expect(WeeklyGoalAchievement.make(weeks: weeks, goal: 3, periodStart: start) == WeeklyGoalAchievement(achieved: 2, total: 3))
        #expect(WeeklyGoalAchievement.make(weeks: [], goal: 3, periodStart: start) == WeeklyGoalAchievement(achieved: 0, total: 0))
        let only = [TrainingWeeks.Week(start: start, count: 2)]
        #expect(WeeklyGoalAchievement.make(weeks: only, goal: 3, periodStart: midweek) == WeeklyGoalAchievement(achieved: 0, total: 0))
        let unfinished = [TrainingWeeks.Week(start: start, count: 2), TrainingWeeks.Week(start: start.addingTimeInterval(7 * day), count: 1)]
        #expect(WeeklyGoalAchievement.make(weeks: unfinished, goal: 3, periodStart: midweek) == WeeklyGoalAchievement(achieved: 0, total: 0))
    }

    @Test func ひとことの伸びは重量で見る種目のうち増えた量が一番大きいもの() {
        let trends = [
            ExerciseTrend(exerciseID: UUID(), exerciseName: "懸垂", metric: .maxReps, values: [5, 15], latest: 15, change: 10),
            ExerciseTrend(exerciseID: UUID(), exerciseName: "スクワット", metric: .estimatedOneRepMax, values: [100, 104], latest: 104, change: 4),
            ExerciseTrend(exerciseID: UUID(), exerciseName: "ベンチプレス", metric: .estimatedOneRepMax, values: [80, 94], latest: 94, change: 14),
            ExerciseTrend(exerciseID: UUID(), exerciseName: "デッドリフト", metric: .estimatedOneRepMax, values: [150, 140], latest: 140, change: -10),
        ]

        #expect(ExerciseTrend.biggestGain(in: trends)?.exerciseName == "ベンチプレス")
        #expect(ExerciseTrend.biggestGain(in: [trends[3]]) == nil)
    }

    @Test func 表示すると増えていない小さな伸びはひとことに出さない() {
        let tiny = ExerciseTrend(exerciseID: UUID(), exerciseName: "スクワット", metric: .estimatedOneRepMax, values: [100, 100.04], latest: 100.04, change: 0.04)

        #expect(ExerciseTrend.biggestGain(in: [tiny]) == nil)
    }

    // MARK: 前の期間

    @Test func 前の期間は同じ長さだけさかのぼり全期間には無い() {
        let now = FixedClock.date
        let start = AnalyticsPeriod.threeMonths.startDate(now: now, calendar: calendar)

        let previous = AnalyticsPeriod.threeMonths.previousStartDate(now: now, calendar: calendar)

        #expect(previous == start.flatMap { calendar.date(byAdding: .month, value: -3, to: $0) })
        #expect(AnalyticsPeriod.all.previousStartDate(now: now, calendar: calendar) == nil)
    }

    // MARK: 部位

    @Test func 部位のバランスは19部位すべてを少ない順に並べ目安で段階を付ける() {
        let rows = MuscleBalance.rows(setsPerWeek: [.midChest: 12, .quadriceps: 6, .lats: 2], target: 10)

        #expect(rows.count == Muscle.allCases.count)
        #expect(rows.last?.muscle == .midChest)
        #expect(rows.last?.level == .enough)
        #expect(rows.first { $0.muscle == .quadriceps }?.level == .moderate)
        #expect(rows.first?.level == .untrained)
        #expect(MuscleBalance.onTargetCount(in: rows) == 1)
    }

    @Test func 同じセット数の部位は全身図の並び順にする() {
        let rows = MuscleBalance.rows(setsPerWeek: [:], target: 10)

        #expect(rows.map(\.muscle) == Muscle.allCases)
    }

    @Test func 部位の推移は週ごとに効き具合を掛けたセット数を出す() {
        let workouts = [
            workout(daysLater: 0, [(.benchPress, [(60, 10), (60, 10)])]),
            workout(daysLater: 14, [(.benchPress, [(60, 10)])]),
        ]
        let weights: [UUID: [Muscle: Double]] = [Exercise.benchPress.id: [.midChest: 1, .triceps: 0.6]]
        let end = FixedClock.date.addingTimeInterval(14 * day)

        let weeks = MuscleTrend.weekly(.triceps, workouts: workouts, weights: { weights[$0] ?? [:] }, from: FixedClock.date, to: end, calendar: calendar)

        #expect(weeks.map(\.sets).count == 3)
        #expect(abs(weeks[0].sets - 1.2) < 0.0001)
        #expect(weeks[1].sets == 0)
        #expect(abs(weeks[2].sets - 0.6) < 0.0001)
    }
}
