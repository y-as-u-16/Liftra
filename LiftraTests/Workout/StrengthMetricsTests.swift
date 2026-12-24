import Foundation
import Testing
@testable import Liftra

struct StrengthMetricsTests {
    @Test func 推定1RMはEpley式で計算する() throws {
        let value = try #require(StrengthMetrics.estimatedOneRepMax(weightKg: 75, reps: 4))

        #expect(abs(value - 85) < 0.0001)
    }

    @Test func 回数が1回なら推定1RMは実際の重量そのもの() {
        #expect(StrengthMetrics.estimatedOneRepMax(weightKg: 100, reps: 1) == 100)
    }

    @Test func 回数が多すぎるセットは推定1RMを出さない() {
        #expect(StrengthMetrics.estimatedOneRepMax(weightKg: 60, reps: 12) != nil)
        #expect(StrengthMetrics.estimatedOneRepMax(weightKg: 60, reps: 13) == nil)
    }

    @Test(arguments: [(0.0, 5), (60.0, 0)])
    func 重量か回数が0なら推定1RMは出さない(weight: Double, reps: Int) {
        #expect(StrengthMetrics.estimatedOneRepMax(weightKg: weight, reps: reps) == nil)
    }

    @Test func 完了した通常セットだけが集計対象になる() {
        let done = WorkoutSet.fixture(weightKg: 60, reps: 10)
        let warmup = WorkoutSet.fixture(weightKg: 40, reps: 10, setType: .warmup)
        let planned = WorkoutSet.fixture(weightKg: 60, reps: 10, completed: false)
        let failure = WorkoutSet.fixture(weightKg: 60, reps: 8, setType: .failure)

        #expect(done.isWorkingSet)
        #expect(!warmup.isWorkingSet)
        #expect(!planned.isWorkingSet)
        #expect(failure.isWorkingSet)
    }

    @Test func ボリュームは重量と回数の積で重量が無ければ出さない() {
        #expect(WorkoutSet.fixture(weightKg: 60, reps: 10).volumeKg == 600)
        #expect(WorkoutSet.fixture(weightKg: nil, reps: 10).volumeKg == nil)
    }

    @Test func トレーニングの総ボリュームはウォームアップを除いて合計する() {
        let workout = Workout.fixture(plan: [(.benchPress, [(60, 10), (80, 5)])], finished: true)
            .settingSetType(.warmup, exercise: Exercise.benchPress.id, setIndex: 0)

        #expect(workout.workingVolumeKg { _ in .lifted } == 400)
        #expect(workout.workingSetCount == 1)
    }
}

extension WorkoutSet {
    static func fixture(
        weightKg: Double? = 60,
        reps: Int? = 10,
        setType: SetType = .normal,
        completed: Bool = true,
        sortOrder: Int = 0
    ) -> WorkoutSet {
        WorkoutSet(
            id: UUID(),
            sortOrder: sortOrder,
            weightKg: weightKg,
            reps: reps,
            durationSeconds: nil,
            setType: setType,
            completedAt: completed ? FixedClock.date : nil,
            source: .manual
        )
    }
}

extension Workout {
    /// テスト用：指定した種目の n 番目のセットの種別を書き換える。
    func settingSetType(_ type: SetType, exercise exerciseID: UUID, setIndex: Int) -> Workout {
        var copy = self
        copy.exercises = exercises.map { exercise in
            guard exercise.exerciseID == exerciseID else { return exercise }
            var updated = exercise
            updated.sets = exercise.sets.enumerated().map { index, set in
                var changed = set
                if index == setIndex { changed.setType = type }
                return changed
            }
            return updated
        }
        return copy
    }
}
