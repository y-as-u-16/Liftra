import Foundation
import Testing
@testable import Liftra

struct PersonalRecordsTests {
    private let day: TimeInterval = 86_400

    private func workout(daysLater days: Double, _ sets: [(Double, Int)], exercise: Exercise = .benchPress) -> Workout {
        Workout.fixture(
            startedAt: FixedClock.date.addingTimeInterval(days * day),
            plan: [(exercise, sets)],
            finished: true
        )
    }

    @Test func 種目ごとに最大重量と最大推定1RMと1セットの最大ボリュームを持つ() throws {
        let history = [
            workout(daysLater: 0, [(60, 10), (70, 5)]),
            workout(daysLater: 3, [(80, 2)]),
        ]

        let records = PersonalRecords.make(from: history)
        let bench = try #require(records[Exercise.benchPress.id])

        #expect(bench.maxWeightKg == 80)
        #expect(bench.maxSetVolumeKg == 600)
        #expect(abs((bench.maxEstimatedOneRepMaxKg ?? 0) - 80 * (1 + 2.0 / 30)) < 0.0001)
        #expect(bench.maxRepsByWeightKg[70] == 5)
    }

    @Test func ウォームアップは自己ベストに含めない() {
        let history = [
            workout(daysLater: 0, [(100, 1), (60, 5)])
                .settingSetType(.warmup, exercise: Exercise.benchPress.id, setIndex: 0),
        ]

        let records = PersonalRecords.make(from: history)

        #expect(records[Exercise.benchPress.id]?.maxWeightKg == 60)
    }

    @Test func 過去の記録を上回ったセットに更新した指標の印が付く() throws {
        let earlier = workout(daysLater: 0, [(70, 5)])
        let today = workout(daysLater: 3, [(70, 6), (75, 3), (60, 5)])

        let marks = PersonalRecords.marks(for: today, history: [earlier, today])
        let sets = try #require(today.exercises.first?.sets)

        #expect(marks[sets[0].id] == [.estimatedOneRepMax, .setVolume, .repsAtWeight])
        // 75 × 3 の推定1RM（82.5）は直前の 70 × 6（84）に届かないので、最大重量だけ。
        #expect(marks[sets[1].id] == [.maxWeight])
        #expect(marks[sets[2].id] == nil)
    }

    @Test func 初めて挙げた重量では同じ重量での最大回数の印を付けない() throws {
        let earlier = workout(daysLater: 0, [(70, 5)])
        let today = workout(daysLater: 3, [(65, 3)])

        let marks = PersonalRecords.marks(for: today, history: [earlier, today])

        #expect(marks.isEmpty)
    }

    @Test func 初めて記録した種目には自己ベストの印を付けない() {
        let first = workout(daysLater: 0, [(70, 5)])

        #expect(PersonalRecords.marks(for: first, history: [first]).isEmpty)
    }

    @Test func 同じトレーニング内で前のセットを上回っても印が付く() throws {
        let earlier = workout(daysLater: 0, [(70, 5)])
        let today = workout(daysLater: 3, [(72.5, 5), (75, 5)])

        let marks = PersonalRecords.marks(for: today, history: [earlier, today])
        let sets = try #require(today.exercises.first?.sets)

        #expect(marks[sets[0].id]?.contains(.maxWeight) == true)
        #expect(marks[sets[1].id]?.contains(.maxWeight) == true)
    }

    @Test func 後のトレーニングは印の判定に影響しない() throws {
        let earlier = workout(daysLater: 0, [(70, 5)])
        let today = workout(daysLater: 3, [(75, 5)])
        let later = workout(daysLater: 6, [(90, 5)])

        let marks = PersonalRecords.marks(for: today, history: [later, earlier, today])
        let set = try #require(today.exercises.first?.sets.first)

        #expect(marks[set.id]?.contains(.maxWeight) == true)
    }
}
