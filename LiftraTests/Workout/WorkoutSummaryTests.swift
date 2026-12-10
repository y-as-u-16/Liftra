import Foundation
import Testing
@testable import Liftra

/// 終了後の今日のまとめ（Issue #80）。
struct WorkoutSummaryTests {
    private let day: TimeInterval = 86_400

    private func workout(daysLater days: Double, _ plan: [(Exercise, [(Double, Int)])]) -> Workout {
        Workout.fixture(startedAt: FixedClock.date.addingTimeInterval(days * day), plan: plan, finished: true)
    }

    @Test func 総重量とセット数と種目数を数える() {
        let today = workout(daysLater: 0, [(.benchPress, [(60, 10), (60, 8)]), (.squat, [(100, 5)])])

        let summary = WorkoutSummary(workout: today, history: [])

        #expect(summary.totalVolumeKg == 600 + 480 + 500)
        #expect(summary.setCount == 3)
        #expect(summary.exerciseCount == 2)
        #expect(summary.name == today.name)
    }

    @Test func 前の記録を超えた種目だけを自己ベストとして挙げる() {
        let earlier = workout(daysLater: 0, [(.benchPress, [(60, 10)]), (.squat, [(100, 5)])])
        let today = workout(daysLater: 3, [(.benchPress, [(65, 10)]), (.squat, [(90, 5)])])

        let summary = WorkoutSummary(workout: today, history: [earlier, today])

        #expect(summary.records.map(\.exerciseID) == [Exercise.benchPress.id])
        #expect(summary.records.first?.weightKg == 65)
    }

    @Test func 後のトレーニングの記録は今日の自己ベストの判定に使わない() {
        let today = workout(daysLater: 0, [(.benchPress, [(60, 10)])])
        let later = workout(daysLater: 3, [(.benchPress, [(50, 5)])])
        let first = workout(daysLater: -3, [(.benchPress, [(55, 10)])])

        let summary = WorkoutSummary(workout: today, history: [first, today, later])

        #expect(summary.records.count == 1)
    }

    @Test func 初めての種目は自己ベストに数えない() {
        let today = workout(daysLater: 0, [(.benchPress, [(60, 10)])])

        let summary = WorkoutSummary(workout: today, history: [today])

        #expect(summary.records.isEmpty)
    }
}
