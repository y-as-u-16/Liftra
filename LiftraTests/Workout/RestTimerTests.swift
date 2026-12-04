import Foundation
import Synchronization
import Testing
@testable import Liftra

struct RestTimerTests {
    private let date = FixedClock.date

    private func workoutWithOneSet() throws -> Workout {
        let (workout, _) = try Workout.start(name: "W", at: date)
            .loggingSet(.fixture(), for: .squat, languageCode: "ja", at: date)
        return workout
    }

    @Test func セットを記録すると種目の休憩時間で休憩が始まる() throws {
        let workout = try workoutWithOneSet()

        let rest = try #require(workout.rest)
        #expect(rest.startedAt == date)
        #expect(rest.endsAt == date.addingTimeInterval(240))
        #expect(rest.remaining(at: date.addingTimeInterval(100)) == 140)
        #expect(!rest.isRunning(at: date.addingTimeInterval(240)))
    }

    @Test func 表で完了にしても休憩が始まる() throws {
        let routine = Routine.fixture(exercises: [(.benchPress, 2)])
        let workout = Workout.start(routine: routine, exercises: [.benchPress], previousRecords: [:], languageCode: "ja", at: date)

        let completed = try workout.applying(
            .completeSet(setID: workout.exercises[0].sets[0].id, weightKg: 60, reps: 8, source: .manual),
            at: date
        )

        #expect(completed.rest?.endsAt == date.addingTimeInterval(TimeInterval(Workout.defaultRestSeconds)))
    }

    @Test func 延長は休憩中だけでき上限を超えない() throws {
        let workout = try workoutWithOneSet()

        let extended = try workout.extendingRest(by: 30, at: date.addingTimeInterval(10))
        #expect(extended.rest?.endsAt == date.addingTimeInterval(270))

        let capped = try workout.extendingRest(by: 10_000, at: date)
        #expect(capped.rest?.endsAt == date.addingTimeInterval(TimeInterval(RestTimer.maxSeconds)))

        #expect(throws: WorkoutError.noRestTimer) {
            try workout.extendingRest(at: date.addingTimeInterval(300))
        }
    }

    @Test func スキップすると休憩が無くなり休憩中でなければ失敗する() throws {
        let workout = try workoutWithOneSet()

        #expect(try workout.skippingRest(at: date).rest == nil)
        #expect(throws: WorkoutError.noRestTimer) {
            try Workout.start(name: "W", at: date).skippingRest(at: date)
        }
    }

    @Test func 取り消しと終了で休憩が止まる() throws {
        let workout = try workoutWithOneSet()

        #expect(try workout.removingLastSet().0.rest == nil)
        #expect(try workout.finished(at: date).rest == nil)
    }

    @Test func 指定した秒数で休憩を始められる() throws {
        let workout = try workoutWithOneSet()

        let started = try workout.startingRest(seconds: 90, at: date)

        #expect(started.rest?.endsAt == date.addingTimeInterval(90))
    }

    @Test func 次のセットは今の種目の最初の予定のセット() throws {
        let routine = Routine.fixture(exercises: [(.benchPress, 2), (.squat, 1)])
        var workout = Workout.start(routine: routine, exercises: [.benchPress, .squat], previousRecords: [:], languageCode: "ja", at: date)
        workout = try workout.applying(.completeSet(setID: workout.exercises[0].sets[0].id, weightKg: 60, reps: 8, source: .manual), at: date)

        let next = try #require(workout.nextSet)
        #expect(next.exerciseName == "ベンチプレス")
        #expect(next.number == 2)
        #expect(next.plannedCount == 2)

        workout = try workout.applying(.completeSet(setID: workout.exercises[0].sets[1].id, weightKg: 60, reps: 8, source: .manual), at: date)
        #expect(workout.nextSet?.exerciseName == "スクワット")
    }

    @Test func 休憩は保存しても読み直せる() async throws {
        let repository = SwiftDataWorkoutRepository(modelContainer: try LiftraModelContainer.make(inMemory: true))
        let workout = try workoutWithOneSet()

        try await repository.updateActive { _ in (workout, ()) }

        #expect(try await repository.active()?.rest == workout.rest)
    }
}

/// 呼ばれた予約・取り消しを記録する通知の Fake。
final class RecordingScheduler: NotificationScheduling {
    enum Call: Equatable {
        case schedule(Date)
        case cancel
    }

    private let calls = Mutex<[Call]>([])

    var recorded: [Call] { calls.withLock { $0 } }

    func schedule(id: String, at date: Date, title: String, body: String) async {
        calls.withLock { $0.append(.schedule(date)) }
    }

    func cancel(id: String) async {
        calls.withLock { $0.append(.cancel) }
    }
}

struct RestTimerSyncTests {
    @Test func 休憩中なら終了予定時刻に通知を予約し休憩が無ければ取り消す() async throws {
        let scheduler = RecordingScheduler()
        let sync = RestTimerNotifications(scheduler: scheduler, now: FixedClock.now)
        let (workout, _) = try Workout.start(name: "W", at: FixedClock.date)
            .loggingSet(.fixture(), for: .squat, languageCode: "ja", at: FixedClock.date)

        await sync.sync(workout)
        await sync.sync(try workout.skippingRest(at: FixedClock.date))
        await sync.sync(nil)

        #expect(scheduler.recorded == [.schedule(FixedClock.date.addingTimeInterval(240)), .cancel, .cancel])
    }

    @Test func Siriの記録でも画面の操作でも書き込みのたびに通知が合わせられる() async throws {
        let scheduler = RecordingScheduler()
        let clock = SteppingClock()
        let dependencies = AppDependencies(
            container: try LiftraModelContainer.make(inMemory: true),
            goals: InMemoryTrainingGoalRepository(restTimerEnabled: true),
            builtIns: StubBuiltInExerciseSource(exercises: [.squat]),
            languageCode: "ja",
            now: clock.now,
            onActiveWorkoutChanged: { await RestTimerNotifications(scheduler: scheduler, now: { FixedClock.date }).sync($0) }
        )

        _ = try await dependencies.logSet.execute(exerciseID: Exercise.squat.id, input: .fixture(source: .siri))
        _ = try await dependencies.restTimer.skip()
        _ = try await dependencies.finishWorkout.execute()

        #expect(scheduler.recorded.count == 3)
        guard case .schedule = scheduler.recorded.first else {
            Issue.record("記録で通知が予約されていない")
            return
        }
        #expect(Array(scheduler.recorded.dropFirst()) == [.cancel, .cancel])
    }

    @Test func 休憩の延長とスキップは実施中のトレーニングに保存される() async throws {
        let dependencies = AppDependencies(
            container: try LiftraModelContainer.make(inMemory: true),
            goals: InMemoryTrainingGoalRepository(restTimerEnabled: true),
            builtIns: StubBuiltInExerciseSource(exercises: [.squat]),
            languageCode: "ja",
            now: { FixedClock.date }
        )
        _ = try await dependencies.logSet.execute(exerciseID: Exercise.squat.id, input: .fixture())

        let extended = try await dependencies.restTimer.extend()
        #expect(extended.rest?.endsAt == FixedClock.date.addingTimeInterval(270))

        _ = try await dependencies.restTimer.skip()
        #expect(try await dependencies.getActiveWorkout.execute()?.rest == nil)
        await #expect(throws: WorkoutError.noRestTimer) {
            try await dependencies.restTimer.skip()
        }
    }
}

struct RestTranslationTests {
    private func render(_ resource: LocalizedStringResource, language: String) -> String {
        var resource = resource
        resource.locale = Locale(identifier: language)
        return String(localized: resource)
    }

    @Test func 休憩と状況の文言に日本語訳がある() throws {
        let (workout, _) = try Workout.start(name: "W", at: FixedClock.date)
            .loggingSet(.fixture(), for: .squat, languageCode: "ja", at: FixedClock.date)
        let rest = try #require(workout.rest)
        let resources: [LocalizedStringResource] = [
            RestMessages.notificationTitle,
            RestMessages.next(nil),
            RestMessages.skipped,
            RestMessages.extended(rest, now: FixedClock.date),
            RestMessages.started(rest, now: FixedClock.date),
            RestMessages.status(workout, now: FixedClock.date),
            RestMessages.previous(nil, exerciseName: "スクワット"),
            WorkoutError.noRestTimer.localizedStringResource,
            ExtendRestTimerIntent.title,
            SkipRestTimerIntent.title,
            StartRestTimerIntent.title,
            GetWorkoutStatusIntent.title,
            GetPreviousRecordIntent.title,
            SelectExerciseIntent.title,
        ]

        for resource in resources {
            #expect(render(resource, language: "ja") != render(resource, language: "en"), "\(resource.key) に日本語訳がありません")
        }
    }
}

struct RestLiveActivityStateTests {
    @Test func ロック画面には次のセットと何セット目かを渡す() throws {
        let routine = Routine.fixture(exercises: [(.benchPress, 3)])
        var workout = Workout.start(routine: routine, exercises: [.benchPress], previousRecords: [:], languageCode: "ja", at: FixedClock.date)
        workout = try workout.applying(
            .completeSet(setID: workout.exercises[0].sets[0].id, weightKg: 60, reps: 8, source: .manual),
            at: FixedClock.date
        )
        let rest = try #require(workout.rest)

        let state = RestLiveActivityController.state(for: workout, rest: rest)

        #expect(state.endsAt == rest.endsAt)
        #expect(state.startedAt == rest.startedAt)
        #expect(state.progressText.contains("2"))
        #expect(state.progressText.contains("3"))
        #expect(state.nextSetText.contains("ベンチプレス"))
    }
}

struct RestTimerReviewFixTests {
    private let date = FixedClock.date

    private func routineWorkout() throws -> Workout {
        let routine = Routine.fixture(exercises: [(.benchPress, 2), (.squat, 1)])
        let workout = Workout.start(routine: routine, exercises: [.benchPress, .squat], previousRecords: [:], languageCode: "ja", at: date)
        return try workout.applying(
            .completeSet(setID: workout.exercises[0].sets[0].id, weightKg: 60, reps: 8, source: .manual),
            at: date
        )
    }

    @Test func 休憩のもとの種目を消すと休憩も止まる() throws {
        let workout = try routineWorkout()
        #expect(workout.rest != nil)

        let removed = try workout.applying(.removeExercise(workoutExerciseID: workout.exercises[0].id), at: date)

        #expect(removed.rest == nil)
    }

    @Test func 休憩のもとのセットの完了を外すと休憩も止まる() throws {
        let workout = try routineWorkout()

        let undone = try workout.applying(.uncompleteSet(setID: workout.exercises[0].sets[0].id), at: date)

        #expect(undone.rest == nil)
    }

    @Test func 完了済みのセットを直しても休憩はやり直さない() throws {
        let workout = try routineWorkout()
        let original = try #require(workout.rest)

        let fixed = try workout.applying(
            .completeSet(setID: workout.exercises[0].sets[0].id, weightKg: 62.5, reps: 8, source: .manual),
            at: date.addingTimeInterval(60)
        )

        #expect(fixed.rest == original)
    }

    @Test func 保存口は保存した値を通知し終了したら実施中なしを通知する() async throws {
        let received = Mutex<[Workout?]>([])
        let repository = NotifyingWorkoutRepository(inner: InMemoryWorkoutRepository()) { workout in
            received.withLock { $0.append(workout) }
        }
        let started = Workout.start(name: "W", at: date)

        try await repository.updateActive { _ in (started, ()) }
        try await repository.updateActive { active in (try active!.finished(at: date), ()) }

        let values = received.withLock { $0 }
        #expect(values.count == 2)
        #expect(values.first??.id == started.id)
        #expect(values.last! == nil)
    }

    @Test func 保存に失敗したら通知しない() async {
        let received = Mutex(0)
        let repository = NotifyingWorkoutRepository(inner: InMemoryWorkoutRepository()) { _ in
            received.withLock { $0 += 1 }
        }

        await #expect(throws: WorkoutError.noActiveWorkout) {
            try await repository.updateActive { _ -> (Workout, Void) in throw WorkoutError.noActiveWorkout }
        }
        #expect(received.withLock { $0 } == 0)
    }

    @Test func 休憩が終わった後の延長は保存されず失敗する() async throws {
        let clock = Mutex(FixedClock.date)
        let dependencies = AppDependencies(
            container: try LiftraModelContainer.make(inMemory: true),
            goals: InMemoryTrainingGoalRepository(restTimerEnabled: true),
            builtIns: StubBuiltInExerciseSource(exercises: [.squat]),
            languageCode: "ja",
            now: { clock.withLock { $0 } }
        )
        _ = try await dependencies.logSet.execute(exerciseID: Exercise.squat.id, input: .fixture())
        clock.withLock { $0 = FixedClock.date.addingTimeInterval(600) }

        await #expect(throws: WorkoutError.noRestTimer) {
            try await dependencies.restTimer.extend()
        }
    }
}
