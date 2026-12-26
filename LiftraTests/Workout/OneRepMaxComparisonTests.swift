import Foundation
import Testing
@testable import Liftra

/// 記録画面の、前回と今回の推定1RM（Issue #149）。
struct OneRepMaxComparisonTests {
    private func previous(_ weightKg: Double?, _ reps: Int?) -> WorkoutSet {
        WorkoutSet(id: UUID(), sortOrder: 0, weightKg: weightKg, reps: reps, durationSeconds: nil,
                   setType: .normal, completedAt: FixedClock.date, source: .manual)
    }

    @Test func 重量を上げて回数が落ちた日も伸びたか比べられる() {
        let comparison = OneRepMaxComparison(previous: previous(80, 8), weightKg: 85, reps: 7)

        #expect(comparison.previousKg.map(WorkoutFormat.estimate) == "101.3")
        #expect(comparison.currentKg.map(WorkoutFormat.estimate) == "104.8")
        #expect(comparison.isImproved)
    }

    @Test func 同じ値や下回ったときは伸びたと言わない() {
        #expect(OneRepMaxComparison(previous: previous(80, 8), weightKg: 80, reps: 8).isImproved == false)
        #expect(OneRepMaxComparison(previous: previous(80, 8), weightKg: 80, reps: 7).isImproved == false)
    }

    @Test(arguments: [(110, 1, 100, 3), (80, 10, 100, 2), (32.5, 8, 37.5, 3)] as [(Double, Int, Double, Int)])
    func 表示が同じ数字なら伸びたと言わない(previousKg: Double, previousReps: Int, weightKg: Double, reps: Int) {
        let comparison = OneRepMaxComparison(previous: previous(previousKg, previousReps), weightKg: weightKg, reps: reps)

        #expect(comparison.isImproved == false)
    }

    @Test func 前回が無ければ今回だけを出し伸びたと言わない() {
        let comparison = OneRepMaxComparison(previous: nil, weightKg: 100, reps: 1)

        #expect(comparison.previousKg == nil)
        #expect(comparison.currentKg == 100)
        #expect(comparison.isImproved == false)
    }

    @Test(arguments: [(nil, 8), (80, nil), (0, 8), (80, 0), (80, 13)] as [(Double?, Int?)])
    func 計算できない入力では数字を出さない(weightKg: Double?, reps: Int?) {
        #expect(OneRepMaxComparison(previous: nil, weightKg: weightKg, reps: reps).currentKg == nil)
        #expect(OneRepMaxComparison(previous: previous(weightKg, reps), weightKg: 80, reps: 8).previousKg == nil)
    }
}
