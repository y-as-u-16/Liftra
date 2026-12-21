import Foundation
import Synchronization
import Testing
@testable import Liftra

/// 終了したトレーニングを続きから記録する（Issue #124）。
struct ResumeWorkoutTests {
    /// 好きなだけ進められる時計。空き時間の長さを決めて確かめるため。
    private final class ManualClock: Sendable {
        private let current = Mutex(FixedClock.date)

        var now: @Sendable () -> Date {
            { [self] in current.withLock { $0 } }
        }

        func advance(minutes: Double) {
            current.withLock { $0 = $0.addingTimeInterval(minutes * 60) }
        }
    }

    private struct Context {
        let dependencies: AppDependencies
        let clock: ManualClock
        let health: InMemoryHealthDataRepository

        func log(weightKg: Double = 100) async throws {
            clock.advance(minutes: 5)
            _ = try await dependencies.logSet.execute(exerciseID: Exercise.squat.id, input: .fixture(weightKg: weightKg, reps: 5))
        }

        /// 5分後に1セットを記録し、さらに5分後に終える。
        func finishWithOneSet() async throws -> Workout {
            try await log()
            clock.advance(minutes: 5)
            return try await dependencies.finishWorkout.execute()
        }
    }

    private func makeContext(onActiveChanged: @escaping @Sendable (Workout?) async -> Void = { _ in }) throws -> Context {
        let clock = ManualClock()
        let health = InMemoryHealthDataRepository(status: .requested, canSave: true)
        let dependencies = AppDependencies(
            container: try LiftraModelContainer.make(inMemory: true),
            goals: InMemoryTrainingGoalRepository(healthExportEnabled: true),
            builtIns: StubBuiltInExerciseSource(exercises: [.squat, .benchPress]),
            health: health,
            languageCode: "ja",
            defaultWorkoutName: "トレーニング",
            now: clock.now,
            onActiveWorkoutChanged: onActiveChanged
        )
        return Context(dependencies: dependencies, clock: clock, health: health)
    }

    // MARK: 続きから記録して終える

    @Test func 続きから記録してもう一度終えても履歴は1件で前後のセットが残る() async throws {
        let context = try makeContext()
        let first = try await context.finishWithOneSet()
        context.clock.advance(minutes: 60)

        let resumed = try await context.dependencies.resumeWorkout.execute(id: first.id)
        #expect(resumed.isInProgress)
        #expect(resumed.completedSetCount == 1)
        #expect(resumed.activeExercise?.exerciseID == Exercise.squat.id)
        #expect(try await context.dependencies.getRecentWorkouts.execute(limit: 10).isEmpty)
        try await context.log(weightKg: 105)
        context.clock.advance(minutes: 5)
        let second = try await context.dependencies.finishWorkout.execute()

        #expect(second.id == first.id)
        #expect(second.startedAt == first.startedAt)
        let history = try await context.dependencies.getRecentWorkouts.execute(limit: 10)
        #expect(history == [second])
        #expect(history.first?.exercises.flatMap(\.completedSets).compactMap(\.weightKg) == [100, 105])
        #expect(try await context.dependencies.getWeeklySummary.execute().workoutCount == 1)
    }

    @Test func 続きからは何回でもでき空き時間はどれも時間に数えない() async throws {
        let context = try makeContext()
        var workout = try await context.finishWithOneSet()

        for _ in 1...3 {
            context.clock.advance(minutes: 60)
            _ = try await context.dependencies.resumeWorkout.execute(id: workout.id)
            workout = try await context.finishWithOneSet()
        }

        #expect(workout.completedSetCount == 4)
        #expect(workout.breaks.count == 3)
        // 最初は始めた瞬間に1セット目を記録して5分、続きは10分ずつ。
        #expect(workout.duration(until: context.clock.now()) == 35 * 60)
        #expect(try await context.dependencies.getRecentWorkouts.execute(limit: 10).count == 1)
    }

    @Test func 続きで何も記録せずに終えても空き時間を二重に数えない() async throws {
        let start = FixedClock.date
        let finished = Workout.fixture(startedAt: start, finished: true)
        let once = try finished.resumed(at: start.addingTimeInterval(3_600)).finished(at: start.addingTimeInterval(3_660))
        let twice = try once.resumed(at: start.addingTimeInterval(7_200))

        #expect(twice.breaks == [DateInterval(start: start.addingTimeInterval(120), end: start.addingTimeInterval(7_200))])
        #expect(twice.duration(until: start.addingTimeInterval(7_260)) == 180)
    }

    @Test func 終了を押し忘れていた時間は空き時間に含める() throws {
        let start = FixedClock.date
        let workout = try Workout.fixture(startedAt: start).finished(at: start.addingTimeInterval(5 * 3_600))

        let resumed = try workout.resumed(at: start.addingTimeInterval(6 * 3_600))

        // 最後のセットは開始の1分後。そこから猶予の10分までを動いていた時間とみなす。
        #expect(resumed.breaks.first?.start == start.addingTimeInterval(11 * 60))
        #expect(resumed.duration(until: start.addingTimeInterval(6 * 3_600)) == 11 * 60)
    }

    // MARK: 再開できない場合

    @Test func 終了から12時間を過ぎると再開できない() async throws {
        let context = try makeContext()
        let finished = try await context.finishWithOneSet()

        context.clock.advance(minutes: 12 * 60)
        #expect(try await context.dependencies.resumeWorkout.isAvailable(for: finished))
        context.clock.advance(minutes: 1)
        #expect(try await context.dependencies.resumeWorkout.isAvailable(for: finished) == false)
        await #expect(throws: WorkoutError.workoutNotResumable) {
            _ = try await context.dependencies.resumeWorkout.execute(id: finished.id)
        }
        #expect(try await context.dependencies.getWorkout.execute(id: finished.id) == finished)
    }

    @Test func あとに別の記録があれば古い方は再開できない() async throws {
        let context = try makeContext()
        let older = try await context.finishWithOneSet()
        let newer = try await context.finishWithOneSet()

        await #expect(throws: WorkoutError.workoutNotResumable) {
            _ = try await context.dependencies.resumeWorkout.execute(id: older.id)
        }
        #expect(try await context.dependencies.resumeWorkout.isAvailable(for: newer))
    }

    @Test func ほかのトレーニングが実施中ならどちらの記録も変えずに断る() async throws {
        let context = try makeContext()
        let finished = try await context.finishWithOneSet()
        try await context.log(weightKg: 60)
        let active = try await context.dependencies.getActiveWorkout.execute()

        await #expect(throws: WorkoutError.anotherWorkoutInProgress) {
            _ = try await context.dependencies.resumeWorkout.execute(id: finished.id)
        }

        #expect(try await context.dependencies.getActiveWorkout.execute() == active)
        #expect(try await context.dependencies.getWorkout.execute(id: finished.id) == finished)
    }

    @Test func すでに続きを始めていればそれを返す() async throws {
        let context = try makeContext()
        let finished = try await context.finishWithOneSet()
        let resumed = try await context.dependencies.resumeWorkout.execute(id: finished.id)
        context.clock.advance(minutes: 1)

        #expect(try await context.dependencies.resumeWorkout.execute(id: finished.id) == resumed)
    }

    @Test func 削除した記録と中止した記録は再開できない() async throws {
        let context = try makeContext()
        let finished = try await context.finishWithOneSet()
        try await context.dependencies.deleteWorkout.execute(id: finished.id)
        await #expect(throws: WorkoutError.workoutNotFound) {
            _ = try await context.dependencies.resumeWorkout.execute(id: finished.id)
        }

        _ = try await context.dependencies.startWorkout.execute()
        let cancelled = try await context.dependencies.finishWorkout.execute()
        await #expect(throws: WorkoutError.workoutNotFound) {
            _ = try await context.dependencies.resumeWorkout.execute(id: cancelled.id)
        }
    }

    // MARK: 破棄・ほかの機能

    @Test func 続きから始めて破棄すると記録ごと消える() async throws {
        let context = try makeContext()
        let finished = try await context.finishWithOneSet()
        _ = try await context.dependencies.resumeWorkout.execute(id: finished.id)

        try await context.dependencies.discardWorkout.execute()

        #expect(try await context.dependencies.getActiveWorkout.execute() == nil)
        #expect(try await context.dependencies.getRecentWorkouts.execute(limit: 10).isEmpty)
        let discarded = try #require(try await context.dependencies.getWorkout.execute(id: finished.id))
        #expect(discarded.status == .cancelled)
        #expect(discarded.exercises.isEmpty)
        #expect(discarded.breaks.isEmpty)
    }

    @Test func もう一度終えるとヘルスケアも1件のまま新しい内容になる() async throws {
        let context = try makeContext()
        let first = try await context.finishWithOneSet()
        context.clock.advance(minutes: 60)
        _ = try await context.dependencies.resumeWorkout.execute(id: first.id)
        let second = try await context.finishWithOneSet()

        #expect(context.health.savedWorkouts == [second])
        #expect(second.healthExportInterval?.end == second.finishedAt)
        #expect(second.healthExportPauses == second.breaks)
    }

    @Test func 続きの分を消して終えるとヘルスケアに書く時間帯は空き時間の前で終わる() throws {
        let start = FixedClock.date
        let finished = Workout.fixture(startedAt: start, finished: true)
        let again = try finished.resumed(at: start.addingTimeInterval(300)).finished(at: start.addingTimeInterval(400))
        #expect(again.healthExportInterval?.end == start.addingTimeInterval(400))
        #expect(again.healthExportPauses.count == 1)

        let later = try finished.resumed(at: start.addingTimeInterval(3_600)).finished(at: start.addingTimeInterval(3_700))
        #expect(later.healthExportInterval?.end == start.addingTimeInterval(120))
        #expect(later.healthExportPauses.isEmpty)
    }

    @Test func メニューから始めた記録を再開してもう一度終えても次は二重に進まない() async throws {
        let context = try makeContext()
        let days = ["A", "B", "C"].enumerated().map { index, name in
            Routine.fixture(name: name, exercises: [(.squat, 3)], sortOrder: index)
        }
        for day in days { _ = try await context.dependencies.saveRoutine.execute(day) }
        let started = try await context.dependencies.startWorkoutFromRoutine.execute(routineID: days[0].id)
        try await context.log()
        _ = try await context.dependencies.finishWorkout.execute()
        #expect(try await context.dependencies.getSplit.execute().nextIndex == 1)

        _ = try await context.dependencies.resumeWorkout.execute(id: started.id)
        try await context.log()
        _ = try await context.dependencies.finishWorkout.execute()

        #expect(try await context.dependencies.getSplit.execute().nextIndex == 1)
    }

    @Test func 再開すると通知やWatchに実施中として伝わる() async throws {
        let received = Mutex<[Workout?]>([])
        let context = try makeContext { workout in received.withLock { $0.append(workout) } }
        let finished = try await context.finishWithOneSet()

        let resumed = try await context.dependencies.resumeWorkout.execute(id: finished.id)

        #expect(received.withLock { $0.last } == .some(resumed))
    }

    @Test func 終了前にWatchで操作した記録は再開したあとに届いても残る() async throws {
        let context = try makeContext()
        try await context.log()
        let issuedAt = context.clock.now().addingTimeInterval(30)
        context.clock.advance(minutes: 5)
        let finished = try await context.dependencies.finishWorkout.execute()
        let exercise = try #require(finished.exercises.first)
        _ = try await context.dependencies.resumeWorkout.execute(id: finished.id)

        _ = try await context.dependencies.logCurrentExerciseSet.execute(
            input: .fixture(source: .appleWatch),
            target: ExerciseTarget(workoutExerciseID: exercise.id, exerciseID: exercise.exerciseID, name: exercise.exerciseName),
            operation: RemoteOperation(workoutID: finished.id, issuedAt: issuedAt)
        )

        #expect(try await context.dependencies.getActiveWorkout.execute()?.completedSetCount == 2)
    }

    @Test func 自己ベストは続きの分も同じトレーニングの記録として判定する() async throws {
        let context = try makeContext()
        let finished = try await context.finishWithOneSet()
        _ = try await context.dependencies.resumeWorkout.execute(id: finished.id)
        try await context.log(weightKg: 120)
        let second = try await context.dependencies.finishWorkout.execute()

        let summary = WorkoutSummary(workout: second, history: [finished])

        #expect(summary.setCount == 2)
        #expect(summary.records == WorkoutSummary(workout: second, history: []).records)
    }
}
