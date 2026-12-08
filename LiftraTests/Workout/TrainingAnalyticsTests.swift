import Foundation
import Testing
@testable import Liftra

struct TrainingAnalyticsTests {
    private let day: TimeInterval = 86_400

    private func workout(daysLater days: Double, _ plan: [(Exercise, [(Double, Int)])]) -> Workout {
        Workout.fixture(startedAt: FixedClock.date.addingTimeInterval(days * day), plan: plan, finished: true)
    }

    @Test func 種目の推移はトレーニングごとに古い順で最大重量と最良の推定1RMを持つ() throws {
        let workouts = [
            workout(daysLater: 3, [(.benchPress, [(80, 2), (70, 8)])]),
            workout(daysLater: 0, [(.benchPress, [(60, 10)]), (.squat, [(100, 5)])]),
            workout(daysLater: 1, [(.squat, [(100, 5)])]),
        ]

        let points = ExerciseProgress.points(for: Exercise.benchPress.id, in: workouts)

        #expect(points.count == 2)
        #expect(points.map(\.maxWeightKg) == [60, 80])
        let latest = try #require(points.last?.bestEstimatedOneRepMaxKg)
        #expect(abs(latest - 70 * (1 + 8.0 / 30)) < 0.0001)
        #expect(points.last?.volumeKg == Double(80 * 2 + 70 * 8))
    }

    @Test func ウォームアップだけの日は推移に含めない() {
        let warmupOnly = workout(daysLater: 0, [(.benchPress, [(40, 10)])])
            .settingSetType(.warmup, exercise: Exercise.benchPress.id, setIndex: 0)

        #expect(ExerciseProgress.points(for: Exercise.benchPress.id, in: [warmupOnly]).isEmpty)
    }

    @Test func 期間の集計は回数とセット数とボリュームと部位別セット数を持つ() {
        let workouts = [
            workout(daysLater: 0, [(.benchPress, [(60, 10), (60, 10)]), (.squat, [(100, 5)])]),
            workout(daysLater: 2, [(.squat, [(100, 5), (100, 5)])]),
        ]
        let groups: [UUID: [MuscleGroup: Double]] = [
            Exercise.benchPress.id: [.chest: 1],
            Exercise.squat.id: [.quadriceps: 1],
        ]

        let summary = TrainingSummary.make(workouts: workouts) { groups[$0] }

        #expect(summary.workoutCount == 2)
        #expect(summary.workingSetCount == 5)
        #expect(summary.volumeKg == Double(1200 + 1500))
        #expect(summary.setsByMuscleGroup == [.chest: 2, .quadriceps: 3])
    }

    @Test func 部位が分からない種目はその他に数える() {
        let workouts = [workout(daysLater: 0, [(.benchPress, [(60, 10)])])]

        let summary = TrainingSummary.make(workouts: workouts) { _ in nil }

        #expect(summary.setsByMuscleGroup == [.other: 1])
    }

    @Test func よく行う種目は集計対象のセット数が多い順に並ぶ() {
        let workouts = [
            workout(daysLater: 0, [(.benchPress, [(60, 10)]), (.squat, [(100, 5), (100, 5)])]),
            workout(daysLater: 1, [(.squat, [(100, 5)])]),
        ]

        let ranked = ExerciseProgress.mostTrained(in: workouts)

        #expect(ranked.map(\.exerciseID) == [Exercise.squat.id, Exercise.benchPress.id])
        #expect(ranked.first?.exerciseName == "スクワット")
    }
}
