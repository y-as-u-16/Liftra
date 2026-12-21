import Foundation
import SwiftData
import Testing
@testable import Liftra

struct SwiftDataWorkoutRepositoryTests {
    private func makeRepository() throws -> (SwiftDataWorkoutRepository, ModelContainer) {
        let container = try LiftraModelContainer.make(inMemory: true)
        return (SwiftDataWorkoutRepository(modelContainer: container), container)
    }

    private func save(_ workout: Workout, to repository: SwiftDataWorkoutRepository) async throws {
        // 完了済みの値は updateActive では作れないため、実施中として保存してから終了させる。
        var draft = workout
        draft.status = .inProgress
        draft.finishedAt = nil
        let inProgress = draft
        try await repository.updateActive { _ in (inProgress, ()) }
        if workout.status != .inProgress {
            try await repository.updateActive { _ in (workout, ()) }
        }
    }

    @Test func 集約を保存して同じ値で読み出せる() async throws {
        let (repository, _) = try makeRepository()
        let workout = Workout.fixture(plan: [(.benchPress, [(75, 4), (77.5, 3)]), (.squat, [(100, 5)])])

        try await save(workout, to: repository)

        #expect(try await repository.active() == workout)
    }

    @Test func 削除したセットは保存先からも消える() async throws {
        let (repository, container) = try makeRepository()
        let workout = Workout.fixture(plan: [(.benchPress, [(75, 4), (77.5, 3)])])
        try await save(workout, to: repository)
        let lastSetID = try #require(workout.lastCompletedSet?.set.id)

        _ = try await repository.updateActive { active in
            let updated = try active!.applying(.removeSet(setID: lastSetID), at: FixedClock.date)
            return (updated, ())
        }

        #expect(try await repository.active()?.completedSetCount == 1)
        let remaining = try ModelContext(container).fetchCount(FetchDescriptor<WorkoutSetModel>())
        #expect(remaining == 1)
    }

    @Test func 終了すると予定のまま残ったセットと空の種目は保存先からも消える() async throws {
        let (repository, container) = try makeRepository()
        var workout = Workout.fixture(plan: [(.benchPress, [(75, 4)])])
        let bench = try #require(workout.exercises.first)
        workout = try workout.applying(.addSet(workoutExerciseID: bench.id), at: FixedClock.date)
        (workout, _) = try workout.addingExercise(.squat, languageCode: "ja")
        try await save(workout, to: repository)
        #expect(try ModelContext(container).fetchCount(FetchDescriptor<WorkoutSetModel>()) == 2)

        let finished = try await repository.updateActive { active in
            let finished = try active!.finished(at: FixedClock.date.addingTimeInterval(3600))
            return (finished, finished)
        }

        #expect(finished.exercises.map(\.exerciseID) == [Exercise.benchPress.id])
        #expect(try ModelContext(container).fetchCount(FetchDescriptor<WorkoutSetModel>()) == 1)
        #expect(try ModelContext(container).fetchCount(FetchDescriptor<WorkoutExerciseModel>()) == 1)
    }

    @Test func transformが投げたら何も保存しない() async throws {
        let (repository, container) = try makeRepository()

        await #expect(throws: WorkoutError.noActiveWorkout) {
            try await repository.updateActive { _ -> (Workout, Void) in throw WorkoutError.noActiveWorkout }
        }
        #expect(try ModelContext(container).fetchCount(FetchDescriptor<WorkoutModel>()) == 0)
    }

    @Test func 実施中を別のトレーニングに差し替えることはできない() async throws {
        let (repository, _) = try makeRepository()
        let active = Workout.fixture()
        try await save(active, to: repository)

        await #expect(throws: WorkoutRepositoryError.self) {
            try await repository.updateActive { _ in (Workout.start(name: "B", at: FixedClock.date), ()) }
        }
        #expect(try await repository.active()?.id == active.id)
    }

    @Test func 実施中が無いときに実施中でないトレーニングは新しく保存しない() async throws {
        let (repository, container) = try makeRepository()
        let finished = Workout.fixture(finished: true)

        await #expect(throws: WorkoutRepositoryError.self) {
            try await repository.updateActive { _ in (finished, ()) }
        }
        #expect(try ModelContext(container).fetchCount(FetchDescriptor<WorkoutModel>()) == 0)
    }

    @Test func 値が変わらなければ更新日時を進めない() async throws {
        let (repository, container) = try makeRepository()
        let workout = Workout.fixture(plan: [(.benchPress, [(75, 4), (75, 4)])])
        try await save(workout, to: repository)
        let before = try ModelContext(container).fetch(FetchDescriptor<WorkoutSetModel>()).map(\.updatedAt)

        try await Task.sleep(for: .milliseconds(20))
        _ = try await repository.updateActive { active in (active!, ()) }

        let after = try ModelContext(container).fetch(FetchDescriptor<WorkoutSetModel>()).map(\.updatedAt)
        #expect(Set(after) == Set(before))
    }

    @Test func 前回記録は21件目より古い履歴からも探せて中止は無視する() async throws {
        let (repository, _) = try makeRepository()
        let oldest = Workout.fixture(startedAt: FixedClock.date, plan: [(.squat, [(100, 5)])], finished: true)
        try await save(oldest, to: repository)
        for day in 1...25 {
            let workout = Workout.fixture(
                startedAt: FixedClock.date.addingTimeInterval(Double(day) * 86_400),
                plan: [(.benchPress, [(75, 4)])],
                finished: true
            )
            try await save(workout, to: repository)
        }
        let cancelled = try Workout.start(name: "C", at: FixedClock.date.addingTimeInterval(30 * 86_400))
            .finished(at: FixedClock.date.addingTimeInterval(30 * 86_400))
        try await save(cancelled, to: repository)

        #expect(try await repository.latestCompleted(containing: Exercise.squat.id)?.id == oldest.id)
    }

    @Test func 完了したトレーニングだけを新しい順に返す() async throws {
        let (repository, _) = try makeRepository()
        let older = Workout.fixture(startedAt: FixedClock.date, finished: true)
        let newer = Workout.fixture(startedAt: FixedClock.date.addingTimeInterval(86_400), finished: true)
        let cancelled = try Workout.start(name: "C", at: FixedClock.date).finished(at: FixedClock.date)
        for workout in [older, cancelled, newer] {
            try await save(workout, to: repository)
        }

        #expect(try await repository.recentCompleted(limit: 10).map(\.id) == [newer.id, older.id])
        #expect(try await repository.completed(since: FixedClock.date.addingTimeInterval(3600)).map(\.id) == [newer.id])
        #expect(try await repository.active() == nil)
    }

    @Test func 前回記録の元は対象種目を含む直近の完了トレーニング() async throws {
        let (repository, _) = try makeRepository()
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
        for workout in [older, newer, squatOnly] {
            try await save(workout, to: repository)
        }

        #expect(try await repository.latestCompleted(containing: Exercise.benchPress.id)?.id == newer.id)
        #expect(try await repository.latestCompleted(containing: UUID()) == nil)
    }

    @Test func 再開は完了済みだけを実施中に戻し断るときは何も変えない() async throws {
        let (repository, _) = try makeRepository()
        let finished = Workout.fixture(finished: true)
        let date = try #require(finished.finishedAt).addingTimeInterval(60)
        try await save(finished, to: repository)

        await #expect(throws: WorkoutError.workoutNotFound) {
            _ = try await repository.resumeCompleted(id: UUID()) { try $0.resumed(at: date) }
        }
        await #expect(throws: WorkoutRepositoryError.activeWorkoutReplaced) {
            _ = try await repository.resumeCompleted(id: finished.id) { $0 }
        }
        #expect(try await repository.workout(id: finished.id) == finished)

        let resumed = try await repository.resumeCompleted(id: finished.id) { try $0.resumed(at: date) }
        #expect(try await repository.active() == resumed)
        await #expect(throws: WorkoutError.anotherWorkoutInProgress) {
            _ = try await repository.resumeCompleted(id: finished.id) { try $0.resumed(at: date) }
        }
        #expect(try await repository.active() == resumed)
    }

    @Test func 空き時間はどの読み出し方でも返る() async throws {
        let (repository, _) = try makeRepository()
        let start = FixedClock.date
        let finished = try Workout.fixture(startedAt: start, finished: true)
            .resumed(at: start.addingTimeInterval(3_600))
            .finished(at: start.addingTimeInterval(4_000))
        try await save(finished, to: repository)
        let day = DateInterval(start: start, duration: 86_400)

        #expect(finished.breaks.count == 1)
        #expect(try await repository.workout(id: finished.id) == finished)
        #expect(try await repository.recentCompleted(limit: 1) == [finished])
        #expect(try await repository.completed(since: start) == [finished])
        #expect(try await repository.completed(in: day) == [finished])
        #expect(try await repository.latestCompleted(containing: Exercise.benchPress.id) == finished)
    }

    @Test func 空き時間も保存して読み出せて記録を消すと一緒に消える() async throws {
        let (repository, container) = try makeRepository()
        let start = FixedClock.date
        let resumed = try Workout.fixture(startedAt: start, finished: true).resumed(at: start.addingTimeInterval(3_600.123))
        try await save(resumed, to: repository)
        #expect(try await repository.active() == resumed)

        let finished = try resumed.finished(at: start.addingTimeInterval(4_000))
        try await repository.updateActive { _ in (finished, ()) }
        #expect(try await repository.recentCompleted(limit: 1) == [finished])

        #expect(try await repository.deleteCompleted(id: finished.id))
        #expect(try ModelContext(container).fetchCount(FetchDescriptor<WorkoutBreakModel>()) == 0)
    }

    @Test func 前の版のストアを今の版で開いても終えた記録が残り続きを始められる() async throws {
        let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appending(path: "Liftra.store")
        let id = UUID()
        let start = FixedClock.date
        try LegacyStore.insert("WorkoutModel", values: [
            "id": id, "name": "胸", "startedAt": start, "finishedAt": start.addingTimeInterval(600), "statusRaw": "completed",
        ], schema: LiftraSchemaV4.self, at: url)

        let repository = SwiftDataWorkoutRepository(modelContainer: try LiftraModelContainer.make(url: url))
        let migrated = try #require(try await repository.workout(id: id))
        #expect(migrated.name == "胸")
        #expect(migrated.breaks.isEmpty)
        let resumed = try await repository.resumeCompleted(id: id) { try $0.resumed(at: start.addingTimeInterval(1_200)) }
        #expect(try await repository.active() == resumed)
    }
}

// 設計書 8.1 / 8.4。Siri と画面から同時に操作されても記録が壊れないことを、本物の保存層で確かめる。
struct WorkoutConcurrencyTests {
    @Test func 実施中が無い状態で同時に記録しても実施中は1件だけになる() async throws {
        let container = try LiftraModelContainer.make(inMemory: true)
        let dependencies = AppDependencies(
            container: container,
            goals: InMemoryTrainingGoalRepository(),
            builtIns: StubBuiltInExerciseSource(exercises: [.benchPress]),
            languageCode: "ja",
            defaultWorkoutName: "トレーニング",
            now: SteppingClock().now
        )
        let count = 30

        try await withThrowingTaskGroup(of: Void.self) { group in
            for index in 0..<count {
                group.addTask {
                    _ = try await dependencies.logSet.execute(
                        exerciseID: Exercise.benchPress.id,
                        input: .fixture(reps: index + 1, source: index.isMultiple(of: 2) ? .siri : .manual)
                    )
                }
            }
            try await group.waitForAll()
        }

        // getActiveWorkout は最新の1件しか返さないため、保存先の行数そのものを数えて重複が無いことを確かめる。
        #expect(try ModelContext(container).fetchCount(FetchDescriptor<WorkoutModel>()) == 1)
        let active = try #require(try await dependencies.getActiveWorkout.execute())
        #expect(active.completedSetCount == count)
        #expect(active.exercises.count == 1)
        #expect(Set(active.exercises[0].sets.map(\.sortOrder)) == Set(0..<count))
        let finished = try await dependencies.finishWorkout.execute()
        #expect(try await dependencies.getActiveWorkout.execute() == nil)
        #expect(finished.completedSetCount == count)
    }

    @Test func 取り消しを同時に実行しても同じセットを二重に消さない() async throws {
        let dependencies = AppDependencies(
            container: try LiftraModelContainer.make(inMemory: true),
            goals: InMemoryTrainingGoalRepository(),
            builtIns: StubBuiltInExerciseSource(exercises: [.benchPress]),
            languageCode: "ja",
            now: SteppingClock().now
        )
        let count = 10
        for index in 0..<count {
            _ = try await dependencies.logSet.execute(exerciseID: Exercise.benchPress.id, input: .fixture(reps: index + 1))
        }

        let removedIDs = await withTaskGroup(of: UUID?.self) { group in
            for _ in 0..<(count + 5) {
                group.addTask { try? await dependencies.undoLastSet.execute().set.id }
            }
            return await group.reduce(into: [UUID]()) { ids, id in
                if let id { ids.append(id) }
            }
        }

        #expect(removedIDs.count == count)
        #expect(Set(removedIDs).count == count)
        #expect(try await dependencies.getActiveWorkout.execute()?.completedSetCount == 0)
    }
}
