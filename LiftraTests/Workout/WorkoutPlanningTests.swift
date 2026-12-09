import Foundation
import Testing
@testable import Liftra

/// 記録中に種目を足す・入れ替える（Issue #80）。
struct WorkoutPlanningTests {
    private let start = FixedClock.date
    private func at(_ seconds: TimeInterval) -> Date { start.addingTimeInterval(seconds) }

    private func planned(_ exercises: [Exercise]) throws -> Workout {
        try exercises.reduce(Workout.start(name: "W", at: start)) { workout, exercise in
            try workout.addingPlannedExercise(exercise, previous: nil, languageCode: "ja")
        }
    }

    @Test func 種目を足すと予定のセットが1つ入る() throws {
        let workout = try planned([.benchPress])

        let bench = try #require(workout.exercises.first)
        #expect(bench.sets.count == 1)
        #expect(bench.sets.first?.completedAt == nil)
        #expect(workout.activeExerciseID == bench.id)
    }

    @Test func 前回の記録があれば足したセットに前回の値が入る() throws {
        let last = Workout.fixture(plan: [(.squat, [(100, 5)])], finished: true)
        let previous = PreviousRecord(workout: last, exerciseID: Exercise.squat.id)

        let workout = try Workout.start(name: "W", at: start)
            .addingPlannedExercise(.squat, previous: previous, languageCode: "ja")

        #expect(workout.exercises.first?.sets.first?.weightKg == 100)
        #expect(workout.exercises.first?.sets.first?.reps == 5)
    }

    @Test func 今の種目に未記録のセットが残っていれば次のセットは今の種目のまま() throws {
        let workout = try planned([.benchPress, .squat])

        let bench = try #require(workout.exercises.first { $0.exerciseID == Exercise.benchPress.id })
        #expect(workout.activeExerciseID == bench.id)
        #expect(workout.nextSet?.exerciseName == "ベンチプレス")
    }

    @Test func 今の種目を記録し終えていれば足した種目が次になる() throws {
        var workout = try planned([.benchPress])
        let set = try #require(workout.exercises.first?.sets.first)
        workout = try workout.applying(.completeSet(setID: set.id, weightKg: 60, reps: 8, source: .manual), at: at(1))

        workout = try workout.addingPlannedExercise(.squat, previous: nil, languageCode: "ja")

        #expect(workout.nextSet?.exerciseName == "スクワット")
    }

    @Test func 追加済みの種目を選ぶとその種目に移るだけで重ねない() throws {
        let workout = try planned([.benchPress, .squat])

        let updated = try workout.addingPlannedExercise(.squat, previous: nil, languageCode: "ja")

        let squat = try #require(updated.exercises.first { $0.exerciseID == Exercise.squat.id })
        #expect(updated.exercises.count == 2)
        #expect(squat.sets.count == 1)
        #expect(updated.activeExerciseID == squat.id)
    }

    @Test func 入れ替えると並び順とセット数を保ち別の種目になる() throws {
        var workout = try planned([.benchPress, .squat])
        let bench = try #require(workout.exercises.first)
        workout = try workout.applying(.addSet(workoutExerciseID: bench.id), at: at(1))

        let replaced = try workout.replacingExercise(bench.id, with: .deadlift, previous: nil, languageCode: "ja")

        let first = try #require(replaced.exercises.sorted { $0.sortOrder < $1.sortOrder }.first)
        #expect(first.exerciseID == Exercise.deadlift.id)
        #expect(first.exerciseName == "デッドリフト")
        #expect(first.sets.count == 2)
        #expect(replaced.exercises.count == 2)
        #expect(replaced.activeExerciseID == first.id)
    }

    @Test func 入れ替えた種目の予定には前回の値が入り元の種目の値は残らない() throws {
        let last = Workout.fixture(plan: [(.deadlift, [(140, 3)])], finished: true)
        var workout = try planned([.benchPress])
        let bench = try #require(workout.exercises.first)
        let set = try #require(bench.sets.first)
        workout = try workout.applying(.updateSet(setID: set.id, weightKg: 60, reps: 8), at: at(1))

        let replaced = try workout.replacingExercise(
            bench.id,
            with: .deadlift,
            previous: PreviousRecord(workout: last, exerciseID: Exercise.deadlift.id),
            languageCode: "ja"
        )

        #expect(replaced.exercises.first?.sets.first?.weightKg == 140)
        #expect(replaced.exercises.first?.sets.first?.reps == 3)
    }

    @Test func 記録済みのセットがある種目は入れ替えない() throws {
        var workout = try planned([.benchPress])
        let bench = try #require(workout.exercises.first)
        let set = try #require(bench.sets.first)
        workout = try workout.applying(.completeSet(setID: set.id, weightKg: 60, reps: 8, source: .manual), at: at(1))

        #expect(throws: WorkoutError.exerciseHasLoggedSets) {
            try workout.replacingExercise(bench.id, with: .deadlift, previous: nil, languageCode: "ja")
        }
    }

    @Test func すでにある種目には入れ替えない() throws {
        let workout = try planned([.benchPress, .squat])
        let bench = try #require(workout.exercises.first)

        #expect(throws: WorkoutError.exerciseAlreadyAdded) {
            try workout.replacingExercise(bench.id, with: .squat, previous: nil, languageCode: "ja")
        }
    }

    @Test func 入れ替えた種目の休憩が動いていたら止める() throws {
        var workout = try planned([.benchPress])
        let bench = try #require(workout.exercises.first)
        workout = try workout.startingRest(for: bench.id, at: at(1))

        let replaced = try workout.replacingExercise(bench.id, with: .deadlift, previous: nil, languageCode: "ja")

        #expect(replaced.rest == nil)
    }

    @Test func ウォームアップを含む種目を入れ替えると種別ごとに前回の値が対応して入る() throws {
        var last = Workout.fixture(plan: [(.deadlift, [(40, 5), (100, 5), (110, 3)])])
        let lastWarmup = try #require(last.exercises.first?.sets.min { $0.sortOrder < $1.sortOrder })
        last = try last.applying(.setType(setID: lastWarmup.id, type: .warmup), at: at(1)).finished(at: at(2))

        var workout = try planned([.benchPress])
        let bench = try #require(workout.exercises.first)
        workout = try workout.applying(.addSet(workoutExerciseID: bench.id), at: at(3))
        workout = try workout.applying(.addSet(workoutExerciseID: bench.id), at: at(4))
        let firstSet = try #require(workout.exercises.first?.sets.min { $0.sortOrder < $1.sortOrder })
        workout = try workout.applying(.setType(setID: firstSet.id, type: .warmup), at: at(5))

        let replaced = try workout.replacingExercise(
            bench.id,
            with: .deadlift,
            previous: PreviousRecord(workout: last, exerciseID: Exercise.deadlift.id),
            languageCode: "ja"
        )

        let sets = try #require(replaced.exercises.first?.sets.sorted { $0.sortOrder < $1.sortOrder })
        #expect(sets.map(\.setType) == [.warmup, .normal, .normal])
        #expect(sets.map(\.weightKg) == [40, 100, 110])
        #expect(sets.allSatisfy { $0.completedAt == nil })
    }

    @Test func 真ん中の種目を入れ替えても前後の並びは変わらない() throws {
        let workout = try planned([.benchPress, .squat, .deadlift])
        let squat = try #require(workout.exercises.first { $0.exerciseID == Exercise.squat.id })
        let row = Exercise.fixture(ja: "ローイング", muscleGroup: .back)

        let replaced = try workout.replacingExercise(squat.id, with: row, previous: nil, languageCode: "ja")

        let ordered = replaced.exercises.sorted { $0.sortOrder < $1.sortOrder }
        #expect(ordered.map(\.exerciseID) == [Exercise.benchPress.id, row.id, Exercise.deadlift.id])
        #expect(ordered.map(\.sortOrder) == [0, 1, 2])
    }

    @Test func 前回の記録が無い種目に入れ替えると元の値は持ち越さない() throws {
        var workout = try planned([.benchPress])
        let bench = try #require(workout.exercises.first)
        let set = try #require(bench.sets.first)
        workout = try workout.applying(.updateSet(setID: set.id, weightKg: 60, reps: 8), at: at(1))

        let replaced = try workout.replacingExercise(bench.id, with: .deadlift, previous: nil, languageCode: "ja")

        #expect(replaced.exercises.first?.sets.first?.weightKg == nil)
        #expect(replaced.exercises.first?.sets.first?.reps == nil)
    }
}
