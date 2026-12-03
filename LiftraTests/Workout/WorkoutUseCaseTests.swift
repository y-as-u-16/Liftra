import Foundation
import Testing
@testable import Liftra

struct WorkoutUseCaseTests {
    private let clock = SteppingClock()

    private func makeLogSet(_ workouts: InMemoryWorkoutRepository) -> LogSetUseCase {
        LogSetUseCase(
            workouts: workouts,
            exercises: InMemoryExerciseRepository(exercises: [.benchPress, .squat]),
            defaultWorkoutName: "トレーニング",
            languageCode: "ja",
            now: clock.now
        )
    }

    // MARK: 開始・終了

    @Test func 実施中が無ければトレーニングを開始できる() async throws {
        let workouts = InMemoryWorkoutRepository()
        let useCase = StartWorkoutUseCase(workouts: workouts, defaultName: "トレーニング", now: clock.now)

        let started = try await useCase.execute()

        #expect(started.name == "トレーニング")
        #expect(await workouts.active() == started)
    }

    @Test func 実施中があれば新しく開始しない() async throws {
        let active = Workout.start(name: "A", at: FixedClock.date)
        let workouts = InMemoryWorkoutRepository(workouts: [active])
        let useCase = StartWorkoutUseCase(workouts: workouts, defaultName: "B", now: clock.now)

        await #expect(throws: WorkoutError.workoutAlreadyInProgress) {
            try await useCase.execute()
        }
        #expect(await workouts.workouts == [active])
    }

    @Test func 実施中を終了すると完了になり実施中が無くなる() async throws {
        let workouts = InMemoryWorkoutRepository(workouts: [.fixture()])
        let useCase = FinishWorkoutUseCase(workouts: workouts, now: clock.now)

        let finished = try await useCase.execute()

        #expect(finished.status == .completed)
        #expect(await workouts.active() == nil)
        #expect(await workouts.recentCompleted(limit: 1) == [finished])
    }

    @Test func 実施中が無いと終了できない() async {
        let useCase = FinishWorkoutUseCase(workouts: InMemoryWorkoutRepository(), now: clock.now)

        await #expect(throws: WorkoutError.noActiveWorkout) {
            try await useCase.execute()
        }
    }

    @Test func 種目の追加は実施中が無ければ開始してから行う() async throws {
        let workouts = InMemoryWorkoutRepository()
        let useCase = AddExerciseToWorkoutUseCase(
            workouts: workouts,
            exercises: InMemoryExerciseRepository(exercises: [.squat]),
            defaultWorkoutName: "トレーニング",
            languageCode: "ja",
            now: clock.now
        )

        let workout = try await useCase.execute(exerciseID: Exercise.squat.id)

        #expect(workout.isInProgress)
        #expect(workout.activeExercise?.exerciseName == "スクワット")
    }

    // MARK: 記録

    @Test func 実施中が無ければ自動で開始して記録する() async throws {
        let workouts = InMemoryWorkoutRepository()

        let logged = try await makeLogSet(workouts).execute(exerciseID: Exercise.benchPress.id, input: .fixture(source: .siri))

        let active = try #require(await workouts.active())
        #expect(active.name == "トレーニング")
        #expect(logged.workoutID == active.id)
        #expect(logged.set.source == .siri)
    }

    @Test func 実施中のトレーニングに記録を足していく() async throws {
        let workouts = InMemoryWorkoutRepository()
        let useCase = makeLogSet(workouts)

        _ = try await useCase.execute(exerciseID: Exercise.benchPress.id, input: .fixture(reps: 1))
        _ = try await useCase.execute(exerciseID: Exercise.squat.id, input: .fixture(reps: 2))

        #expect(await workouts.workouts.count == 1)
        #expect(await workouts.active()?.completedSetCount == 2)
    }

    @Test func 存在しない種目や範囲外の値では開始も記録もしない() async {
        let workouts = InMemoryWorkoutRepository()
        let useCase = makeLogSet(workouts)

        await #expect(throws: WorkoutError.exerciseNotFound) {
            try await useCase.execute(exerciseID: UUID(), input: .fixture())
        }
        await #expect(throws: WorkoutError.invalidWeight) {
            try await useCase.execute(exerciseID: Exercise.benchPress.id, input: .fixture(weightKg: -1))
        }
        #expect(await workouts.workouts.isEmpty)
    }

    @Test func 今の種目に重量と回数だけで記録できる() async throws {
        let workouts = InMemoryWorkoutRepository()
        _ = try await makeLogSet(workouts).execute(exerciseID: Exercise.squat.id, input: .fixture(weightKg: 100, reps: 5))
        let useCase = LogCurrentExerciseSetUseCase(workouts: workouts, now: clock.now)

        let logged = try await useCase.execute(input: .fixture(weightKg: 105, reps: 3, source: .siri))

        #expect(logged.exerciseID == Exercise.squat.id)
        #expect(await workouts.active()?.completedSetCount == 2)
    }

    @Test func 実施中が無いと今の種目では記録できない() async {
        let useCase = LogCurrentExerciseSetUseCase(workouts: InMemoryWorkoutRepository(), now: clock.now)

        await #expect(throws: WorkoutError.noCurrentExercise) {
            try await useCase.execute(input: .fixture())
        }
    }

    // MARK: 繰り返し・取り消し

    @Test func 実施中の直前のセットを繰り返す() async throws {
        let workouts = InMemoryWorkoutRepository()
        _ = try await makeLogSet(workouts).execute(exerciseID: Exercise.squat.id, input: .fixture(weightKg: 100, reps: 5))
        let useCase = RepeatLastSetUseCase(workouts: workouts, defaultWorkoutName: "トレーニング", now: clock.now)

        let repeated = try await useCase.execute(source: .siri)

        #expect(repeated.exerciseID == Exercise.squat.id)
        #expect(repeated.set.weightKg == 100)
        #expect(await workouts.active()?.completedSetCount == 2)
    }

    @Test func 実施中にセットが無ければ前回のトレーニングの最後のセットを繰り返す() async throws {
        let previous = Workout.fixture(plan: [(.benchPress, [(75, 4)]), (.squat, [(100, 5)])], finished: true)
        let workouts = InMemoryWorkoutRepository(workouts: [previous])
        let useCase = RepeatLastSetUseCase(workouts: workouts, defaultWorkoutName: "トレーニング", now: clock.now)

        let repeated = try await useCase.execute(source: .siri)

        let active = try #require(await workouts.active())
        #expect(active.id != previous.id)
        #expect(repeated.exerciseID == Exercise.squat.id)
        #expect(repeated.set.reps == 5)
    }

    @Test func 記録が1件も無ければ繰り返せない() async {
        let workouts = InMemoryWorkoutRepository()
        let useCase = RepeatLastSetUseCase(workouts: workouts, defaultWorkoutName: "トレーニング", now: clock.now)

        await #expect(throws: WorkoutError.noPreviousSet) {
            try await useCase.execute(source: .siri)
        }
        #expect(await workouts.workouts.isEmpty)
    }

    @Test func 取り消しは実施中の直前のセットだけを消す() async throws {
        let workouts = InMemoryWorkoutRepository()
        let logSet = makeLogSet(workouts)
        _ = try await logSet.execute(exerciseID: Exercise.benchPress.id, input: .fixture(reps: 1))
        _ = try await logSet.execute(exerciseID: Exercise.benchPress.id, input: .fixture(reps: 2))

        let removed = try await UndoLastSetUseCase(workouts: workouts).execute()

        #expect(removed.set.reps == 2)
        #expect(await workouts.active()?.completedSetCount == 1)
    }

    @Test func 終了したトレーニングのセットは取り消さない() async {
        let workouts = InMemoryWorkoutRepository(workouts: [.fixture(finished: true)])

        await #expect(throws: WorkoutError.noSetToUndo) {
            try await UndoLastSetUseCase(workouts: workouts).execute()
        }
    }

    // MARK: 読み取り

    @Test func 前回記録は対象種目を含む直近の完了トレーニングから取る() async throws {
        let older = Workout.fixture(startedAt: FixedClock.date, plan: [(.benchPress, [(70, 5)])], finished: true)
        let newer = Workout.fixture(
            startedAt: FixedClock.date.addingTimeInterval(86_400),
            plan: [(.benchPress, [(75, 4)])],
            finished: true
        )
        let squatOnly = Workout.fixture(
            startedAt: FixedClock.date.addingTimeInterval(2 * 86_400),
            plan: [(.squat, [(100, 5)])],
            finished: true
        )
        let useCase = GetPreviousRecordUseCase(workouts: InMemoryWorkoutRepository(workouts: [older, newer, squatOnly]))

        let record = try await useCase.execute(exerciseID: Exercise.benchPress.id)

        #expect(record?.sets.map(\.weightKg) == [75])
    }

    @Test func 週の集計は今週の完了トレーニングから作る() async throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        calendar.firstWeekday = 2
        let now = Date(timeIntervalSince1970: 1_796_212_800)
        let thisWeek = Workout.fixture(startedAt: now.addingTimeInterval(-86_400), finished: true)
        let lastWeek = Workout.fixture(startedAt: now.addingTimeInterval(-7 * 86_400), finished: true)
        let useCase = GetWeeklySummaryUseCase(
            workouts: InMemoryWorkoutRepository(workouts: [thisWeek, lastWeek]),
            goals: InMemoryTrainingGoalRepository(),
            calendar: calendar,
            now: { now }
        )

        let summary = try await useCase.execute(goal: 3)

        #expect(summary.workoutCount == 1)
    }
}
