import Foundation
import Testing
@testable import Liftra

/// 成長グラフ（Issue #79）。
struct ProgressChartTests {
    @Test(arguments: [
        [53.3, 60, 95],
        [42, 42, 36.7, 38.7],
        [80],
        [0.5, 1],
        [12, 15, 20],
    ])
    func 縦軸はすべての点を枠の内側に収め端に乗せない(values: [Double]) throws {
        let domain = try #require(ProgressChartScale.domain(for: values))
        let low = try #require(values.min())
        let high = try #require(values.max())

        #expect(domain.lowerBound < low)
        #expect(domain.upperBound > high)
        #expect(domain.lowerBound >= 0)
    }

    @Test(arguments: [
        [53.3, 60, 95],
        [42, 42, 36.7, 38.7],
        [80],
        [0.5, 1],
        [12, 15, 20],
        [1000, 1002.5],
    ])
    func 目盛りは枠の上下端に引き切りのよい等間隔にする(values: [Double]) throws {
        let axis = try #require(ProgressChartScale.axis(for: values))
        let first = try #require(axis.ticks.first)
        let last = try #require(axis.ticks.last)
        let steps = zip(axis.ticks.dropFirst(), axis.ticks).map { $0 - $1 }
        let step = try #require(steps.first)

        #expect(first == axis.domain.lowerBound)
        #expect(abs(last - axis.domain.upperBound) < step / 1000)
        #expect(steps.allSatisfy { abs($0 - step) < step / 1000 })
        #expect((3...8).contains(axis.ticks.count))
    }

    @Test func 値が無ければ縦軸を決めない() {
        #expect(ProgressChartScale.domain(for: []) == nil)
    }

    @Test func 点ごとに元のセットを持つ() throws {
        let workout = Workout.fixture(plan: [(.benchPress, [(80, 2), (70, 8), (50, 15)])], finished: true)

        let point = try #require(ExerciseProgress.points(for: Exercise.benchPress.id, in: [workout]).first)

        #expect(ProgressMetric.estimatedOneRepMax.sourceSet(of: point) == LoggedSetValue(weightKg: 70, reps: 8))
        #expect(ProgressMetric.maxWeight.sourceSet(of: point) == LoggedSetValue(weightKg: 80, reps: 2))
        #expect(ProgressMetric.maxReps.sourceSet(of: point) == LoggedSetValue(weightKg: 50, reps: 15))
    }

    @Test(arguments: [
        (ProgressMetric.estimatedOneRepMax, 95.0, "95.0"),
        (.estimatedOneRepMax, 53.333, "53.3"),
        (.maxWeight, 95, "95.0"),
        (.maxWeight, 92.5, "92.5"),
        (.maxWeight, 91.25, "91.25"),
        (.maxReps, 12, "12"),
    ])
    func 値は指標ごとに同じ桁で出す(metric: ProgressMetric, value: Double, expected: String) {
        #expect(metric.format(value) == expected)
    }

    @Test func 増減も値と同じ桁で符号を付ける() {
        #expect(ProgressMetric.estimatedOneRepMax.formatChange(14) == "+14.0")
        #expect(ProgressMetric.estimatedOneRepMax.formatChange(5.333) == "+5.3")
        #expect(ProgressMetric.maxWeight.formatChange(-2.5) == "−2.5")
        #expect(ProgressMetric.maxReps.formatChange(0) == "±0")
        #expect(ProgressMetric.estimatedOneRepMax.formatChange(0.04) == "±0.0")
    }

    @Test func 最近の記録は続けて同じ重さのセットを回数だけで並べる() {
        let sets = [
            LoggedSetValue(weightKg: 75, reps: 8),
            LoggedSetValue(weightKg: 75, reps: 7),
            LoggedSetValue(weightKg: 70, reps: 10),
            LoggedSetValue(weightKg: nil, reps: 12),
        ]

        #expect(SetText.summary(sets).hasPrefix("75 kg × 8, 7 / 70 kg × 10 / "))
    }
}
