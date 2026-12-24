import Foundation
import Testing
@testable import Liftra

/// 補助つき種目は、補助が軽いほど良い記録（Issue #135）。
struct AssistedExerciseTests {
    private static let assisted = Exercise.fixture(ja: "アシスト懸垂", trackingType: .assistedWeightAndReps)

    private func workout(
        daysLater days: Double,
        _ sets: [(Double, Int)],
        exercise: Exercise = AssistedExerciseTests.assisted
    ) -> Workout {
        Workout.fixture(
            startedAt: FixedClock.date.addingTimeInterval(days * 86_400),
            plan: [(exercise, sets)],
            finished: true
        )
    }

    private func meaning(_ id: UUID) -> WeightMeaning {
        id == Self.assisted.id ? .assistance : .lifted
    }

    private func marks(_ today: Workout, after earlier: Workout) throws -> [Set<PersonalRecordKind>] {
        let marks = PersonalRecords.marks(for: today, history: [earlier], weightMeaning: meaning)
        return try #require(today.exercises.first).sets.map { marks[$0.id] ?? [] }
    }

    // MARK: 自己ベスト

    @Test func 補助を減らすと自己ベストになり増やすとならない() throws {
        let earlier = workout(daysLater: 0, [(30, 8)])

        #expect(try marks(workout(daysLater: 3, [(25, 8)]), after: earlier) == [[.leastAssistance]])
        #expect(try marks(workout(daysLater: 3, [(40, 12)]), after: earlier) == [[]])
    }

    @Test func 補助を外せたら自己ベストになる() throws {
        let earlier = workout(daysLater: 0, [(5, 8)])

        #expect(try marks(workout(daysLater: 3, [(0, 3)]), after: earlier) == [[.leastAssistance]])
    }

    @Test func 同じ補助で回数が増えると回数の自己ベストになる() throws {
        let earlier = workout(daysLater: 0, [(30, 8)])

        #expect(try marks(workout(daysLater: 3, [(30, 10)]), after: earlier) == [[.repsAtWeight]])
        #expect(try marks(workout(daysLater: 3, [(30, 8)]), after: earlier) == [[]])
    }

    @Test func 初めて記録した補助つき種目には印を付けない() throws {
        let first = workout(daysLater: 0, [(30, 8)])

        let marks = PersonalRecords.marks(for: first, history: [], weightMeaning: meaning)

        #expect(marks.isEmpty)
    }

    @Test func まとめと最近の自己ベストも補助が軽い方を良い記録にする() {
        let first = workout(daysLater: 0, [(30, 8)])
        let lighter = workout(daysLater: 3, [(20, 6)])
        let heavier = workout(daysLater: 6, [(40, 8)])

        let better = WorkoutSummary(workout: lighter, history: [first], weightMeaning: meaning)
        let worse = WorkoutSummary(workout: heavier, history: [first, lighter], weightMeaning: meaning)

        #expect(better.records.map(\.weightKg) == [20])
        #expect(better.records.first?.kinds == [.leastAssistance])
        #expect(worse.records.isEmpty)
        #expect(PersonalRecords.events(in: [first, lighter, heavier], weightMeaning: meaning).map(\.workoutID) == [lighter.id])
    }

    // MARK: 総重量

    @Test func 補助の重さは総重量に入れずほかの種目はそのまま足す() {
        let mixed = Workout.fixture(plan: [(Self.assisted, [(30, 8)]), (.benchPress, [(60, 10)])], finished: true)

        #expect(mixed.workingVolumeKg(weightMeaning: meaning) == 600)
        #expect(WorkoutSummary(workout: mixed, history: [], weightMeaning: meaning).totalVolumeKg == 600)
        #expect(TrainingSummary.make(workouts: [mixed], weightMeaning: meaning) { _ in nil }.volumeKg == 600)
        #expect(WorkoutShare(workout: mixed, history: [], exercises: [Self.assisted, .benchPress]).totalVolumeKg == 600)
        #expect(mixed.workingSetCount == 2)
    }

    // MARK: 分析

    @Test func 成長の点は一番軽い補助を持ち重量や推定1RMや総重量を持たない() throws {
        let today = workout(daysLater: 0, [(30, 8), (20, 5), (20, 6)])

        let point = try #require(ExerciseProgress.points(for: Self.assisted.id, in: [today], weightMeaning: .assistance).first)

        #expect(point.minAssistanceKg == 20)
        #expect(point.leastAssistanceSet == LoggedSetValue(weightKg: 20, reps: 6))
        #expect(point.maxWeightKg == nil)
        #expect(point.bestEstimatedOneRepMaxKg == nil)
        #expect(point.volumeKg == 0)
        #expect(ProgressMetric.available(for: [point]) == [.leastAssistance])
    }

    @Test func 種目の自己ベストは初めて一番軽い補助に届いた日になる() throws {
        let days = [workout(daysLater: 0, [(30, 8)]), workout(daysLater: 3, [(20, 6)]), workout(daysLater: 6, [(20, 6)]), workout(daysLater: 9, [(40, 8)])]
        let points = ExerciseProgress.points(for: Self.assisted.id, in: days, weightMeaning: .assistance)

        let bests = ExerciseBests.make(points: points)

        #expect(bests.leastAssistance?.value == 20)
        #expect(bests.leastAssistance?.workoutID == days[1].id)
        #expect(bests.topWeight == nil)
        #expect(bests.estimatedOneRepMax == nil)
    }

    @Test func 補助の増減は一番伸びた種目に選ばない() {
        let points = ExerciseProgress.points(
            for: Self.assisted.id,
            in: [workout(daysLater: 0, [(20, 8)]), workout(daysLater: 3, [(40, 8)])],
            weightMeaning: .assistance
        )
        let trend = ExerciseTrend.make(exerciseID: Self.assisted.id, exerciseName: "アシスト懸垂", points: points, from: nil)

        #expect(trend.metric == .leastAssistance)
        #expect(trend.change == 20)
        #expect(ExerciseTrend.biggestGain(in: [trend]) == nil)
    }

    @Test func グラフで目立たせる値は補助なら最小でほかは最大() {
        #expect(ProgressMetric.leastAssistance.best(of: [30, 20, 40]) == 20)
        #expect(ProgressMetric.maxWeight.best(of: [30, 20, 40]) == 40)
        #expect(ProgressMetric.maxWeight.best(of: []) == nil)
    }

    // MARK: 種目の性質

    @Test func 重量の意味は記録方式と器具から決まる() {
        #expect(Self.assisted.weightMeaning == .assistance)
        let pullUp = Exercise(
            id: UUID(), masterKey: nil, names: ["ja": "懸垂"], aliases: [],
            muscleGroup: .back, equipment: .bodyweight, trackingType: .repsOnly, isCustom: false
        )
        #expect(pullUp.weightMeaning == .addedToBodyweight)
        #expect(Exercise.benchPress.weightMeaning == .lifted)
    }
}
