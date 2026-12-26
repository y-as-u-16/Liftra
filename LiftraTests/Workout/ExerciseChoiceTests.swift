import Foundation
import Testing
@testable import Liftra

/// 記録中に、今日の種目から次にやるものを選ぶ（Issue #145）。
struct ExerciseChoiceTests {
    private let start = FixedClock.date

    private func routineWorkout(_ plan: [(Exercise, Int)] = [(.benchPress, 2), (.squat, 2), (.deadlift, 2)]) -> Workout {
        Workout.start(
            routine: Routine.fixture(exercises: plan),
            exercises: plan.map(\.0),
            previousRecords: [:],
            languageCode: "ja",
            at: start
        )
    }

    private func completing(_ exercise: Exercise, sets count: Int, in workout: Workout, at date: Date? = nil) throws -> Workout {
        let target = try #require(workout.exercises.first { $0.exerciseID == exercise.id })
        return try target.sets.filter { $0.completedAt == nil }.prefix(count).reduce(workout) { workout, set in
            try workout.applying(.completeSet(setID: set.id, weightKg: 60, reps: 8, source: .manual), at: date ?? start)
        }
    }

    private func names(_ exercises: [WorkoutExercise]) -> [String] {
        exercises.map(\.exerciseName)
    }

    // MARK: 選ぶ一覧

    @Test func 途中の種目はこれからに残り終えた種目だけが分かれる() throws {
        var workout = try completing(.benchPress, sets: 2, in: routineWorkout())
        workout = try completing(.deadlift, sets: 1, in: workout)

        #expect(names(workout.exercisesToDo) == ["スクワット", "デッドリフト"])
        #expect(names(workout.finishedExercises) == ["ベンチプレス"])
    }

    @Test func セットの無い種目は終えた種目に入れない() throws {
        var workout = routineWorkout([(.benchPress, 1), (.squat, 1)])
        let set = try #require(workout.orderedExercises.last?.sets.first)
        workout = try workout.applying(.removeSet(setID: set.id), at: start)

        #expect(names(workout.exercisesToDo) == ["ベンチプレス", "スクワット"])
        #expect(workout.finishedExercises.isEmpty)
    }

    // MARK: 終える前の確認

    @Test func 手つかずの種目だけが残っていれば確かめない() throws {
        let workout = try completing(.benchPress, sets: 2, in: routineWorkout())

        #expect(workout.unfinishedSetCount == 0)
        #expect(workout.needsFinishConfirmation == false)
    }

    @Test func やりかけの種目に残るセットだけを数えて確かめる() throws {
        let workout = try completing(.benchPress, sets: 1, in: routineWorkout())

        #expect(workout.unfinishedSetCount == 1)
        #expect(workout.needsFinishConfirmation)
    }

    @Test func 記録が無いときと消えるメモがあるときは確かめる() throws {
        let untouched = routineWorkout()
        #expect(untouched.needsFinishConfirmation)

        var workout = try completing(.benchPress, sets: 2, in: untouched)
        let squat = try #require(workout.exercises.first { $0.exerciseID == Exercise.squat.id })
        workout = try workout.applying(.setExerciseNote(workoutExerciseID: squat.id, text: "混んでいた"), at: start)
        #expect(workout.needsFinishConfirmation)
    }

    // MARK: 続きから

    @Test func 続きからは残していた予定と手つかずの種目と今の種目が戻る() throws {
        var plan = try completing(.benchPress, sets: 1, in: routineWorkout())
        let deadlift = try #require(plan.exercises.first { $0.exerciseID == Exercise.deadlift.id })
        plan = try plan.applying(.selectExercise(workoutExerciseID: deadlift.id), at: start)
        let finished = try plan.finished(at: start.addingTimeInterval(60))

        let resumed = try finished.resumed(at: start.addingTimeInterval(120), restoring: plan)

        #expect(resumed.orderedExercises == plan.orderedExercises)
        #expect(resumed.activeExerciseID == deadlift.id)
        #expect(resumed.isInProgress)
        #expect(resumed.breaks.count == 1)
    }

    @Test func 終えた後に届いた記録は予定の1つとして入り予定が増えない() throws {
        let plan = try completing(.benchPress, sets: 1, in: routineWorkout())
        let bench = try #require(plan.orderedExercises.first)
        let target = ExerciseTarget(workoutExerciseID: bench.id, exerciseID: bench.exerciseID, name: bench.exerciseName)
        let operation = RemoteOperation(workoutID: plan.id, issuedAt: start.addingTimeInterval(30))
        let (finished, late) = try plan.finished(at: start.addingTimeInterval(60)).amendingFinished(by: operation) {
            try $0.loggingSet(.fixture(source: .appleWatch), to: target, at: operation.issuedAt)
        }

        let resumed = try finished.resumed(at: start.addingTimeInterval(120), restoring: plan)

        let sets = try #require(resumed.orderedExercises.first).sets
        #expect(sets.count == 2)
        #expect(sets.map(\.sortOrder) == [0, 1])
        #expect(sets.last?.id == late.set.id)
        #expect(resumed.completedSetCount == 2)
        #expect(names(resumed.orderedExercises) == ["ベンチプレス", "スクワット", "デッドリフト"])
    }

    @Test func 終えた後に手つかずの種目の記録が届いても同じ種目が2つ並ばない() throws {
        var plan = try completing(.benchPress, sets: 2, in: routineWorkout())
        plan.activeExerciseID = nil
        let squat = try #require(plan.orderedExercises.first { $0.exerciseID == Exercise.squat.id })
        let target = ExerciseTarget(workoutExerciseID: squat.id, exerciseID: squat.exerciseID, name: squat.exerciseName)
        let operation = RemoteOperation(workoutID: plan.id, issuedAt: start.addingTimeInterval(30))
        let (finished, late) = try plan.finished(at: start.addingTimeInterval(60)).amendingFinished(by: operation) {
            try $0.loggingSet(.fixture(source: .appleWatch), to: target, at: operation.issuedAt)
        }

        let resumed = try finished.resumed(at: start.addingTimeInterval(120), restoring: plan)

        #expect(resumed.orderedExercises.map(\.id) == plan.orderedExercises.map(\.id))
        let sets = try #require(resumed.orderedExercises.first { $0.id == squat.id }).sets
        #expect(sets.map(\.id) == [late.set.id, squat.sets[1].id])
        #expect(resumed.activeExerciseID == squat.id)
        #expect(resumed.completedSetCount == 3)
    }

    @Test func 終えた後に届いた新しい種目は末尾に残る() throws {
        let plan = try completing(.benchPress, sets: 2, in: routineWorkout([(.benchPress, 2), (.squat, 1)]))
        let target = ExerciseTarget(workoutExerciseID: UUID(), exerciseID: Exercise.deadlift.id, name: "デッドリフト")
        let operation = RemoteOperation(workoutID: plan.id, issuedAt: start.addingTimeInterval(30))
        let (finished, _) = try plan.finished(at: start.addingTimeInterval(60)).amendingFinished(by: operation) {
            try $0.loggingSet(.fixture(source: .appleWatch), to: target, at: operation.issuedAt)
        }

        let resumed = try finished.resumed(at: start.addingTimeInterval(120), restoring: plan)

        #expect(names(resumed.orderedExercises) == ["ベンチプレス", "スクワット", "デッドリフト"])
        #expect(resumed.orderedExercises.map(\.sortOrder) == [0, 1, 2])
    }

    @Test func 終えた後に取り消されたセットは予定に戻る() throws {
        var plan = try completing(.benchPress, sets: 1, in: routineWorkout())
        plan = try completing(.benchPress, sets: 1, in: plan, at: start.addingTimeInterval(20))
        let operation = RemoteOperation(workoutID: plan.id, issuedAt: start.addingTimeInterval(30))
        let (finished, _) = try plan.finished(at: start.addingTimeInterval(60)).amendingFinished(by: operation) {
            try $0.removingSet(recordedAt: start.addingTimeInterval(20), by: operation)
        }

        let resumed = try finished.resumed(at: start.addingTimeInterval(120), restoring: plan)

        let sets = try #require(resumed.orderedExercises.first).sets
        #expect(sets.map { $0.completedAt != nil } == [true, false])
    }

    @Test func 別のトレーニングの予定は混ぜない() throws {
        let finished = try completing(.benchPress, sets: 1, in: routineWorkout()).finished(at: start.addingTimeInterval(60))

        let resumed = try finished.resumed(at: start.addingTimeInterval(120), restoring: routineWorkout())

        #expect(names(resumed.exercises) == ["ベンチプレス"])
    }
}
