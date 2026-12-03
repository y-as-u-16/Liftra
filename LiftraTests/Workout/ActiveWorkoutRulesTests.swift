import Foundation
import Testing
@testable import Liftra

/// トレーニング中の記録の正確さ（docs/ui-spec-phase4.md 5章、Issue #21）。
struct ActiveWorkoutRulesTests {
    private let date = FixedClock.date

    private func previous(_ sets: [(Double, Int)], warmups: Int = 0) -> PreviousRecord? {
        var workout = Workout.fixture(plan: [(.benchPress, sets)], finished: true)
        for index in 0..<warmups {
            workout = workout.settingSetType(.warmup, exercise: Exercise.benchPress.id, setIndex: index)
        }
        return PreviousRecord(workout: workout, exerciseID: Exercise.benchPress.id)
    }

    private func started(sets: Int = 3, previous: PreviousRecord?) -> Workout {
        Workout.start(
            routine: .fixture(exercises: [(.benchPress, sets)]),
            exercises: [.benchPress],
            previousRecords: previous.map { [Exercise.benchPress.id: $0] } ?? [:],
            languageCode: "ja",
            at: date
        )
    }

    private func completing(_ workout: Workout, setIndex: Int, weightKg: Double, reps: Int = 8) throws -> Workout {
        let set = workout.exercises[0].sets[setIndex]
        return try workout.applying(
            .completeSet(setID: set.id, weightKg: weightKg, reps: reps, source: .manual),
            at: date.addingTimeInterval(60)
        )
    }

    // MARK: 重量の引き継ぎ

    @Test func 今日上げた重量を同じ予定重量の残りのセットに引き継ぐ() throws {
        let workout = started(previous: previous([(60, 8), (60, 8), (60, 8)]))

        let updated = try completing(workout, setIndex: 0, weightKg: 62.5)

        #expect(updated.exercises[0].sets.map(\.weightKg) == [62.5, 62.5, 62.5])
        #expect(updated.exercises[0].sets[1].completedAt == nil)
    }

    @Test func 予定の重量が違うセットは上書きしない() throws {
        let workout = started(previous: previous([(60, 10), (70, 8), (80, 6)]))

        let updated = try completing(workout, setIndex: 0, weightKg: 62.5)

        #expect(updated.exercises[0].sets.map(\.weightKg) == [62.5, 70, 80])
    }

    @Test func ウォームアップの重量は本番のセットに引き継がない() throws {
        var workout = started(previous: previous([(60, 8), (60, 8), (60, 8)]))
        workout = try workout.applying(.setType(setID: workout.exercises[0].sets[0].id, type: .warmup), at: date)

        let updated = try completing(workout, setIndex: 0, weightKg: 40)

        #expect(updated.exercises[0].sets.map(\.weightKg) == [40, 60, 60])
    }

    @Test func ドロップセットには引き継がない() throws {
        var workout = started(previous: previous([(60, 8), (60, 8), (60, 8)]))
        workout = try workout.applying(.setType(setID: workout.exercises[0].sets[2].id, type: .dropSet), at: date)

        let updated = try completing(workout, setIndex: 0, weightKg: 62.5)

        #expect(updated.exercises[0].sets.map(\.weightKg) == [62.5, 62.5, 60])
    }

    @Test func 完了済みのセットを直したときは他のセットを変えない() throws {
        let workout = try completing(started(previous: previous([(60, 8), (60, 8), (60, 8)])), setIndex: 0, weightKg: 60)

        let corrected = try completing(workout, setIndex: 0, weightKg: 65)

        #expect(corrected.exercises[0].sets.map(\.weightKg) == [65, 60, 60])
    }

    @Test func 記録する前に予定の重量を変えても残りのセットに引き継ぐ() throws {
        let workout = started(previous: previous([(60, 8), (60, 8), (60, 8)]))
        let first = workout.exercises[0].sets[0]

        let adjusted = try workout.applying(.updateSet(setID: first.id, weightKg: 62.5, reps: 8), at: date)
        let completed = try completing(adjusted, setIndex: 0, weightKg: 62.5)

        #expect(completed.exercises[0].sets.map(\.weightKg) == [62.5, 62.5, 62.5])
    }

    @Test func 完了済みのセットの重量を直しても予定は変えない() throws {
        let workout = try completing(started(previous: previous([(60, 8), (60, 8), (60, 8)])), setIndex: 0, weightKg: 60)
        let first = workout.exercises[0].sets[0]

        let corrected = try workout.applying(.updateSet(setID: first.id, weightKg: 65, reps: 8), at: date)

        #expect(corrected.exercises[0].sets.map(\.weightKg) == [65, 60, 60])
    }

    @Test func Siriで記録した重量も残りのセットに引き継ぐ() throws {
        let workout = started(previous: previous([(60, 8), (60, 8), (60, 8)]))

        let (updated, _) = try workout.loggingSet(
            .fixture(weightKg: 62.5, reps: 8, source: .siri),
            for: .benchPress,
            languageCode: "ja",
            at: date.addingTimeInterval(60)
        )

        #expect(updated.exercises[0].sets.map(\.weightKg) == [62.5, 62.5, 62.5])
    }

    @Test func 前のセットには引き継がない() throws {
        let workout = started(previous: previous([(60, 8), (60, 8), (60, 8)]))

        let updated = try completing(workout, setIndex: 1, weightKg: 62.5)

        #expect(updated.exercises[0].sets.map(\.weightKg) == [60, 62.5, 62.5])
    }

    @Test func 限界までのセットには引き継ぐ() throws {
        var workout = started(previous: previous([(60, 8), (60, 8), (60, 8)]))
        workout = try workout.applying(.setType(setID: workout.exercises[0].sets[2].id, type: .failure), at: date)

        let updated = try completing(workout, setIndex: 0, weightKg: 62.5)

        #expect(updated.exercises[0].sets.map(\.weightKg) == [62.5, 62.5, 62.5])
    }

    @Test func ウォームアップの予定を変えても本番の予定は変えない() throws {
        var workout = started(previous: previous([(60, 8), (60, 8), (60, 8)]))
        let first = workout.exercises[0].sets[0]
        workout = try workout.applying(.setType(setID: first.id, type: .warmup), at: date)

        let updated = try workout.applying(.updateSet(setID: first.id, weightKg: 40, reps: 10), at: date)

        #expect(updated.exercises[0].sets.map(\.weightKg) == [40, 60, 60])
    }

    @Test func 別の種目には引き継がない() throws {
        let workout = Workout.start(
            routine: .fixture(exercises: [(.benchPress, 2), (.squat, 2)]),
            exercises: [.benchPress, .squat],
            previousRecords: try [Exercise.benchPress.id: #require(previous([(60, 8), (60, 8)]))],
            languageCode: "ja",
            at: date
        )
        let squatBefore = workout.exercises[1].sets.map(\.weightKg)

        let updated = try completing(workout, setIndex: 0, weightKg: 62.5)

        #expect(updated.exercises[0].sets.map(\.weightKg) == [62.5, 62.5])
        #expect(updated.exercises[1].sets.map(\.weightKg) == squatBefore)
    }

    @Test func Siriで記録したドロップセットの重量は引き継がない() throws {
        let workout = started(previous: previous([(60, 8), (60, 8), (60, 8)]))

        let (updated, _) = try workout.loggingSet(
            SetInput(weightKg: 40, reps: 12, setType: .dropSet, source: .siri),
            for: .benchPress,
            languageCode: "ja",
            at: date.addingTimeInterval(60)
        )

        #expect(updated.exercises[0].sets.map(\.weightKg) == [40, 60, 60])
    }

    @Test func 今日重さを変えたあとに足すセットは今日の重さになる() throws {
        let record = previous([(80, 5), (80, 5), (80, 5)])
        let workout = try completing(started(previous: record), setIndex: 0, weightKg: 100)

        let updated = try workout.applying(.addSet(workoutExerciseID: workout.exercises[0].id), previous: record, at: date)

        #expect(updated.exercises[0].sets.map(\.weightKg) == [100, 100, 100, 100])
    }

    // MARK: 前回との突き合わせ

    @Test func ルーティンの予定にはウォームアップを除いた前回の値を入れる() {
        let workout = started(sets: 2, previous: previous([(40, 10), (60, 8), (62.5, 6)], warmups: 1))

        #expect(workout.exercises[0].sets.map(\.weightKg) == [60, 62.5])
    }

    @Test func 前回の値はウォームアップ同士と本番同士で突き合わせる() throws {
        let record = try #require(previous([(40, 10), (60, 8), (62.5, 6)], warmups: 1))

        #expect(record.matchingSet(type: .warmup, ordinal: 0)?.weightKg == 40)
        #expect(record.matchingSet(type: .normal, ordinal: 0)?.weightKg == 60)
        #expect(record.matchingSet(type: .failure, ordinal: 1)?.weightKg == 62.5)
        // 前回より多く組んだら、同じ種類の最後のセットを使う。
        #expect(record.matchingSet(type: .normal, ordinal: 5)?.weightKg == 62.5)
        #expect(record.matchingSet(type: .warmup, ordinal: 1)?.weightKg == 40)
    }

    @Test func 前回にウォームアップが無ければウォームアップの前回は無い() throws {
        let record = try #require(previous([(60, 8)]))

        #expect(record.matchingSet(type: .warmup, ordinal: 0) == nil)
    }

    @Test func セットを足すと本番セットの順番で前回の値が入る() throws {
        let record = previous([(40, 10), (60, 8), (62.5, 6), (65, 5)], warmups: 1)
        let workout = started(sets: 2, previous: record)

        let updated = try workout.applying(.addSet(workoutExerciseID: workout.exercises[0].id), previous: record, at: date)

        #expect(updated.exercises[0].sets.map(\.weightKg) == [60, 62.5, 65])
    }

    // MARK: セットの種類

    @Test(arguments: SetType.allCases)
    func セットの種類をメニューから選べる(type: SetType) throws {
        let workout = started(previous: nil)

        let updated = try workout.applying(.setType(setID: workout.exercises[0].sets[1].id, type: type), at: date)

        #expect(updated.exercises[0].sets[1].setType == type)
    }
}
