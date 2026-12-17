import Foundation
import Testing
@testable import Liftra

/// 操作してから遅れて届く記録（Watch が圏外のとき。docs/watch.md 2章）。
struct RemoteOperationTests {
    private let start = FixedClock.date

    private func at(_ seconds: TimeInterval) -> Date {
        start.addingTimeInterval(seconds)
    }

    private func routineWorkout(_ plan: [(Exercise, Int)] = [(.benchPress, 3), (.squat, 2)]) -> Workout {
        Workout.start(
            routine: Routine.fixture(exercises: plan),
            exercises: [.benchPress, .squat],
            previousRecords: [:],
            languageCode: "ja",
            at: start
        )
    }

    private func target(_ workout: Workout, _ index: Int) -> ExerciseTarget {
        let exercise = workout.exercises[index]
        return ExerciseTarget(workoutExerciseID: exercise.id, exerciseID: exercise.exerciseID, name: exercise.exerciseName)
    }

    private func input(_ weightKg: Double, _ reps: Int) -> SetInput {
        SetInput(weightKg: weightKg, reps: reps, source: .appleWatch)
    }

    private func log(_ workouts: InMemoryWorkoutRepository) -> LogCurrentExerciseSetUseCase {
        LogCurrentExerciseSetUseCase(workouts: workouts, now: { FixedClock.date.addingTimeInterval(10_000) })
    }

    // MARK: 記録

    @Test func 届いた時刻ではなく操作した時刻で指定した種目に記録する() async throws {
        let workout = routineWorkout()
        let workouts = InMemoryWorkoutRepository(workouts: [workout])

        // 今の種目はベンチプレス。画面に出ていたスクワットに入らないといけない。
        let logged = try await log(workouts).execute(
            input: input(100, 5),
            target: target(workout, 1),
            operation: RemoteOperation(workoutID: workout.id, issuedAt: at(60))
        )

        #expect(logged.exerciseName == "スクワット")
        #expect(logged.set.completedAt == at(60))
        #expect(logged.set.source == .appleWatch)
        let active = try #require(await workouts.active())
        #expect(active.exercises[0].completedSets.isEmpty)
        #expect(active.exercises[1].completedSets.count == 1)
        #expect(active.exercises[1].sets.count == 2)
        #expect(active.rest?.startedAt == at(60))
    }

    @Test func 同じ操作をもう一度記録しても増えない() async throws {
        let workout = routineWorkout()
        let workouts = InMemoryWorkoutRepository(workouts: [workout])
        let operation = RemoteOperation(workoutID: workout.id, issuedAt: at(60))

        for _ in 0..<2 {
            _ = try await log(workouts).execute(input: input(60, 10), target: target(workout, 0), operation: operation)
        }

        #expect(await workouts.active()?.completedSetCount == 1)
    }

    @Test func 時刻が同じでもiPhoneで記録したセットとは別に数える() async throws {
        let manual = SetInput(weightKg: 60, reps: 10, source: .manual)
        let (workout, _) = try routineWorkout().loggingSet(manual, for: .benchPress, languageCode: "ja", at: at(60))
        let workouts = InMemoryWorkoutRepository(workouts: [workout])

        for seconds in [60, 60.5] as [TimeInterval] {
            _ = try await log(workouts).execute(
                input: input(60, 10),
                target: target(workout, 0),
                operation: RemoteOperation(workoutID: workout.id, issuedAt: at(seconds))
            )
        }

        #expect(await workouts.active()?.completedSetCount == 3)
    }

    @Test func 終了したトレーニングに同じ操作がもう一度届いても増えない() async throws {
        let (original, finished) = try finishedWorkout()
        let workouts = InMemoryWorkoutRepository(workouts: [finished])
        // 終了と同じ時刻の操作は、終了前のものとして扱う。
        let operation = RemoteOperation(workoutID: finished.id, issuedAt: at(600))

        for _ in 0..<2 {
            _ = try await log(workouts).execute(input: input(60, 8), target: target(original, 0), operation: operation)
        }

        #expect(await workouts.workout(id: finished.id)?.completedSetCount == 2)
    }

    @Test func 後からiPhoneで記録していれば今の種目と休憩は変えない() async throws {
        var workout = routineWorkout()
        (workout, _) = try workout.loggingSet(input(100, 5), for: .squat, languageCode: "ja", at: at(120))
        let workouts = InMemoryWorkoutRepository(workouts: [workout])

        _ = try await log(workouts).execute(
            input: input(60, 10),
            target: target(workout, 0),
            operation: RemoteOperation(workoutID: workout.id, issuedAt: at(60))
        )

        let active = try #require(await workouts.active())
        #expect(active.completedSetCount == 2)
        #expect(active.activeExerciseID == workout.activeExerciseID)
        #expect(active.rest == workout.rest)
    }

    @Test func iPhoneで消した種目でも記録は残す() async throws {
        let original = routineWorkout()
        let workout = try original.applying(.removeExercise(workoutExerciseID: original.exercises[1].id), at: at(30))
        let workouts = InMemoryWorkoutRepository(workouts: [workout])

        let logged = try await log(workouts).execute(
            input: input(100, 5),
            target: target(original, 1),
            operation: RemoteOperation(workoutID: workout.id, issuedAt: at(60))
        )

        #expect(logged.exerciseID == Exercise.squat.id)
        #expect(await workouts.active()?.exercises.count == 2)
    }

    // MARK: 終了したトレーニング

    private func finishedWorkout() throws -> (original: Workout, finished: Workout) {
        let original = routineWorkout()
        let (logged, _) = try original.loggingSet(input(60, 10), for: .benchPress, languageCode: "ja", at: at(60))
        return (original, try logged.finished(at: at(600)))
    }

    @Test func 終了した後に届いても終了前の操作なら履歴に足す() async throws {
        let (original, finished) = try finishedWorkout()
        let workouts = InMemoryWorkoutRepository(workouts: [finished])

        // 終了時にセットの無い種目は消えているが、そこへの記録も残す。
        _ = try await log(workouts).execute(
            input: input(100, 5),
            target: target(original, 1),
            operation: RemoteOperation(workoutID: finished.id, issuedAt: at(300))
        )

        let saved = try #require(await workouts.workout(id: finished.id))
        #expect(saved.status == .completed)
        #expect(saved.finishedAt == at(600))
        #expect(saved.rest == nil)
        #expect(saved.activeExerciseID == nil)
        #expect(saved.exercises.map(\.exerciseName) == ["ベンチプレス", "スクワット"])
        #expect(saved.exercises.allSatisfy { $0.sets.count == 1 && $0.completedSets.count == 1 })
        #expect(await workouts.active() == nil)
    }

    @Test func 終了した後の操作は失敗にして何も変えない() async throws {
        let (original, finished) = try finishedWorkout()
        let workouts = InMemoryWorkoutRepository(workouts: [finished])

        await #expect(throws: WorkoutError.workoutEnded) {
            try await log(workouts).execute(
                input: input(60, 10),
                target: target(original, 0),
                operation: RemoteOperation(workoutID: finished.id, issuedAt: at(601))
            )
        }
        #expect(await workouts.workouts == [finished])
    }

    @Test func 次のトレーニングが始まっていても元のトレーニングに足す() async throws {
        let (original, finished) = try finishedWorkout()
        let next = Workout.start(name: "次", at: at(700))
        let workouts = InMemoryWorkoutRepository(workouts: [finished, next])

        _ = try await log(workouts).execute(
            input: input(60, 8),
            target: target(original, 0),
            operation: RemoteOperation(workoutID: finished.id, issuedAt: at(300))
        )

        #expect(await workouts.workout(id: finished.id)?.completedSetCount == 2)
        #expect(await workouts.active() == next)
    }

    @Test func 破棄したトレーニングには足さない() async throws {
        let original = routineWorkout()
        let discarded = try original.discarded(at: at(600))
        let workouts = InMemoryWorkoutRepository(workouts: [discarded])

        await #expect(throws: WorkoutError.workoutEnded) {
            try await log(workouts).execute(
                input: input(60, 10),
                target: target(original, 0),
                operation: RemoteOperation(workoutID: discarded.id, issuedAt: at(60))
            )
        }
        #expect(await workouts.workouts == [discarded])
    }

    // MARK: 取り消し

    /// ベンチプレス（60秒）を記録した後に、スクワット（120秒）を記録したトレーニング。
    private func twoSetWorkout() throws -> Workout {
        let (first, _) = try routineWorkout().loggingSet(input(60, 10), for: .benchPress, languageCode: "ja", at: at(60))
        return try first.loggingSet(input(100, 5), for: .squat, languageCode: "ja", at: at(120)).0
    }

    private func undo(
        _ workouts: InMemoryWorkoutRepository,
        in workoutID: UUID,
        recordedAt: TimeInterval,
        issuedAt: TimeInterval
    ) async throws -> LoggedSet {
        try await UndoLastSetUseCase(workouts: workouts)
            .execute(recordedAt: at(recordedAt), operation: RemoteOperation(workoutID: workoutID, issuedAt: at(issuedAt)))
    }

    /// 操作がスクワットの記録より前でも後でも、Watch に出ていたのはベンチプレス。
    @Test(arguments: [90, 180] as [TimeInterval])
    func 取り消しはWatchに出ていたセットに効きiPhoneで記録したセットは消さない(issuedAt: TimeInterval) async throws {
        let workout = try twoSetWorkout()
        let workouts = InMemoryWorkoutRepository(workouts: [workout])

        let removed = try await undo(workouts, in: workout.id, recordedAt: 60, issuedAt: issuedAt)

        #expect(removed.exerciseName == "ベンチプレス")
        let active = try #require(await workouts.active())
        #expect(active.lastCompletedSet?.exerciseName == "スクワット")
        #expect(active.completedSetCount == 1)
        #expect(active.rest == workout.rest)
    }

    @Test func 最後のセットを取り消すと休憩も消える() async throws {
        let workout = try twoSetWorkout()
        let workouts = InMemoryWorkoutRepository(workouts: [workout])

        _ = try await undo(workouts, in: workout.id, recordedAt: 120, issuedAt: 130)

        #expect(await workouts.active()?.rest == nil)
    }

    @Test func 送受信や保存で時刻の小数が丸まっても同じセットとみなす() throws {
        let workout = try twoSetWorkout()

        #expect(workout.completedSet(recordedAt: at(60.000_001))?.exerciseName == "ベンチプレス")
        #expect(workout.completedSet(recordedAt: at(60.01)) == nil)
    }

    @Test func 同じ取り消しがもう一度届いても別のセットは消さない() async throws {
        let workout = try twoSetWorkout()
        let workouts = InMemoryWorkoutRepository(workouts: [workout])
        _ = try await undo(workouts, in: workout.id, recordedAt: 120, issuedAt: 130)

        await #expect(throws: WorkoutError.noSetToUndo) {
            try await undo(workouts, in: workout.id, recordedAt: 120, issuedAt: 130)
        }
        #expect(await workouts.active()?.completedSetCount == 1)
    }

    @Test func 終了したトレーニングの取り消しはセットごと消す() async throws {
        let finished = try twoSetWorkout().finished(at: at(600))
        let next = Workout.start(name: "次", at: at(700))
        let workouts = InMemoryWorkoutRepository(workouts: [finished, next])

        _ = try await undo(workouts, in: finished.id, recordedAt: 120, issuedAt: 130)

        let saved = try #require(await workouts.workout(id: finished.id))
        #expect(saved.status == .completed)
        #expect(saved.exercises.map(\.exerciseName) == ["ベンチプレス"])
        #expect(await workouts.active() == next)
    }

    @Test func 終了したトレーニングの最後の1セットは取り消さない() async throws {
        let (_, finished) = try finishedWorkout()
        let workouts = InMemoryWorkoutRepository(workouts: [finished])

        await #expect(throws: WorkoutError.workoutEnded) {
            try await undo(workouts, in: finished.id, recordedAt: 60, issuedAt: 200)
        }
        #expect(await workouts.workouts == [finished])
    }

    /// 次のトレーニングを実施中に届いても、そちらには触れない。
    @Test func 終了後の操作や破棄したトレーニングへの取り消しと休憩は失敗にする() async throws {
        let original = try twoSetWorkout()
        let next = try Workout.start(name: "次", at: at(700))
            .loggingSet(input(80, 8), for: .benchPress, languageCode: "ja", at: at(710)).0
        for ended in [try original.finished(at: at(600)), try original.discarded(at: at(600))] {
            let workouts = InMemoryWorkoutRepository(workouts: [ended, next])
            let restTimer = RestTimerUseCase(workouts: workouts, now: { FixedClock.date })
            let operation = RemoteOperation(workoutID: ended.id, issuedAt: at(720))

            await #expect(throws: WorkoutError.workoutEnded) {
                try await undo(workouts, in: ended.id, recordedAt: 120, issuedAt: 720)
            }
            await #expect(throws: WorkoutError.workoutEnded) { try await restTimer.skip(operation: operation) }
            await #expect(throws: WorkoutError.workoutEnded) { try await restTimer.extend(operation: operation) }
            #expect(await workouts.workouts == [ended, next])
        }
    }

    // MARK: 休憩

    @Test func 休憩の操作は操作した時刻で判定する() async throws {
        let (workout, _) = try routineWorkout().loggingSet(input(60, 10), for: .benchPress, languageCode: "ja", at: at(60))
        let endsAt = try #require(workout.rest?.endsAt)
        let workouts = InMemoryWorkoutRepository(workouts: [workout])
        let restTimer = RestTimerUseCase(workouts: workouts, now: { endsAt.addingTimeInterval(1000) })

        let extended = try await restTimer.extend(operation: RemoteOperation(workoutID: workout.id, issuedAt: at(90)))
        #expect(extended.rest?.endsAt == endsAt.addingTimeInterval(TimeInterval(RestTimer.extensionSeconds)))

        let skipped = try await restTimer.skip(operation: RemoteOperation(workoutID: workout.id, issuedAt: at(100)))
        #expect(skipped.rest == nil)
    }

    @Test func 操作より後に始まった休憩は変えない() async throws {
        let (workout, _) = try routineWorkout().loggingSet(input(60, 10), for: .benchPress, languageCode: "ja", at: at(60))
        let workouts = InMemoryWorkoutRepository(workouts: [workout])
        let restTimer = RestTimerUseCase(workouts: workouts, now: FixedClock.now)
        let operation = RemoteOperation(workoutID: workout.id, issuedAt: at(30))

        await #expect(throws: WorkoutError.noRestTimer) { try await restTimer.skip(operation: operation) }
        await #expect(throws: WorkoutError.noRestTimer) { try await restTimer.extend(operation: operation) }
        #expect(await workouts.active()?.rest == workout.rest)
    }
}
