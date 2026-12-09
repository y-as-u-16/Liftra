import Foundation
import Testing
@testable import Liftra

/// 分析の部位別（Issue #79）。ホームの筋肉マップと同じ数え方で、12区分から細かい部位に開ける。
struct MuscleLoadsTests {
    private let day: TimeInterval = 86_400
    private let calendar = Calendar(identifier: .gregorian)

    private let bench = Exercise.benchPress.with(muscleTargets: [
        MuscleTarget(muscle: .midChest, emphasis: .high),
        MuscleTarget(muscle: .upperChest, emphasis: .medium),
        MuscleTarget(muscle: .triceps, emphasis: .medium),
        MuscleTarget(muscle: .frontDelts, emphasis: .low),
    ])
    private let squat = Exercise.squat.with(muscleTargets: [
        MuscleTarget(muscle: .quadriceps, emphasis: .high),
        MuscleTarget(muscle: .glutes, emphasis: .medium),
    ])

    private func workout(daysLater days: Double, _ plan: [(Exercise, [(Double, Int)])]) -> Workout {
        Workout.fixture(startedAt: FixedClock.date.addingTimeInterval(days * day), plan: plan, finished: true)
    }

    /// 1週間ちょうど（今日を含めて7日）に均す期間。
    private var oneWeek: (start: Date, end: Date) {
        (FixedClock.date, FixedClock.date.addingTimeInterval(6 * day))
    }

    @Test func 区分の値は同じ区分の筋肉で一番効く重みで数え細かい部位はホームと同じ値になる() throws {
        let workouts = [workout(daysLater: 0, [(bench, [(60, 10), (60, 10)])])]

        let loads = MuscleLoads.make(workouts: workouts, exercises: [bench], from: oneWeek.start, to: oneWeek.end, calendar: calendar)

        let chest = try #require(loads.first { $0.group == .chest })
        #expect(chest.setsPerWeek == 2)
        #expect(chest.muscles == [MuscleLoad(muscle: .midChest, setsPerWeek: 2), MuscleLoad(muscle: .upperChest, setsPerWeek: 1.2)])
        let homeSets = MuscleVolume.setsPerWeek(
            sets: TrainingSummary.setsByMuscle(workouts: workouts) { _ in bench.muscleWeights },
            from: oneWeek.start,
            to: oneWeek.end,
            calendar: calendar
        )
        for muscle in chest.muscles {
            #expect(homeSets[muscle.muscle] == muscle.setsPerWeek)
        }
    }

    @Test func 複数週の期間は日ごとの記録を足して週の数で割る() throws {
        let workouts = [
            workout(daysLater: 0, [(bench, [(60, 10)])]),
            workout(daysLater: 10, [(bench, [(60, 10), (60, 10), (60, 10)])]),
        ]
        let twoWeeksEnd = FixedClock.date.addingTimeInterval(13 * day)

        let loads = MuscleLoads.make(workouts: workouts, exercises: [bench], from: FixedClock.date, to: twoWeeksEnd, calendar: calendar)

        let chest = try #require(loads.first { $0.group == .chest })
        #expect(chest.setsPerWeek == 2)
        #expect(chest.muscles.first { $0.muscle == .midChest }?.setsPerWeek == 2)
    }

    @Test func 筋肉が1つしかない区分は開く中身を持たず多い順に並ぶ() {
        let workouts = [workout(daysLater: 0, [(bench, [(60, 10)]), (squat, [(100, 5), (100, 5), (100, 5)])])]

        let loads = MuscleLoads.make(workouts: workouts, exercises: [bench, squat], from: oneWeek.start, to: oneWeek.end, calendar: calendar)

        #expect(loads.map(\.group) == [.quadriceps, .glutes, .chest, .triceps, .shoulders])
        #expect(loads.first { $0.group == .triceps }?.muscles == [])
    }

    @Test func 表示が0点0になるほど少ない区分と部位は出さない() {
        // 1年（約52週）に5セット。肩は少なめ（0.3）なので週あたり約0.03で「0.0」と出てしまう。
        let start = FixedClock.date
        let end = start.addingTimeInterval(364 * day)
        let workouts = [workout(daysLater: 0, [(bench, Array(repeating: (60, 10), count: 5))])]

        let loads = MuscleLoads.make(workouts: workouts, exercises: [bench], from: start, to: end, calendar: calendar)

        #expect(loads.contains { $0.group == .chest })
        #expect(!loads.contains { $0.group == .shoulders })
        #expect(loads.allSatisfy { $0.setsPerWeek >= MuscleLoads.minimumShown })
    }

    @Test func 部位の分からない種目はその他に1セットと数える() {
        let workouts = [workout(daysLater: 0, [(bench, [(60, 10)])])]

        let loads = MuscleLoads.make(workouts: workouts, exercises: [], from: oneWeek.start, to: oneWeek.end, calendar: calendar)

        #expect(loads == [MuscleGroupLoad(group: .other, setsPerWeek: 1, muscles: [])])
    }
}
