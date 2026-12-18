import Foundation
import Synchronization
import Testing
@testable import Liftra

/// Watch の命令を受けてから保存するまで（docs/watch.md 2章・6章）。
final class WatchCommandProcessorTests {
    private struct SaveError: Error {}

    private let suiteName = "WatchCommandProcessorTests-\(UUID().uuidString)"
    private let clock = SteppingClock()

    deinit {
        UserDefaults().removePersistentDomain(forName: suiteName)
    }

    private func makeDependencies(restTimerEnabled: Bool = true) throws -> AppDependencies {
        AppDependencies(
            container: try LiftraModelContainer.make(inMemory: true),
            goals: InMemoryTrainingGoalRepository(restTimerEnabled: restTimerEnabled),
            builtIns: StubBuiltInExerciseSource(exercises: [.benchPress, .squat]),
            languageCode: "ja",
            defaultWorkoutName: "トレーニング",
            now: clock.now
        )
    }

    private func makeProcessor(_ dependencies: AppDependencies) -> WatchCommandProcessor {
        WatchCommandProcessor(
            ledger: WatchCommandLedger(suiteName: suiteName),
            execute: WatchCommandHandler(dependencies).execute
        )
    }

    /// ベンチプレスを1セット記録した実施中のトレーニング。
    private func startBench(_ dependencies: AppDependencies) async throws -> Workout {
        _ = try await dependencies.logSet.execute(exerciseID: Exercise.benchPress.id, input: .fixture(weightKg: 60, reps: 10))
        return try #require(await dependencies.getActiveWorkout.execute())
    }

    private func command(_ action: WatchCommand.Action, for workout: Workout) -> WatchCommand {
        WatchCommand(id: UUID(), issuedAt: clock.now(), workoutID: workout.id, action: action)
    }

    private func log(_ workout: Workout, weightKg: Double = 62.5, reps: Int = 8) -> WatchCommand {
        let exercise = workout.exercises[0]
        let target = WatchExercise(
            workoutExerciseID: exercise.id, exerciseID: exercise.exerciseID, name: exercise.exerciseName
        )
        return command(.logSet(target, kind: SetType.normal.rawValue, weightKg: weightKg, reps: reps), for: workout)
    }

    private func undo(_ logged: WatchCommand, for workout: Workout) -> WatchCommand {
        command(.undoSet(recordedAt: logged.issuedAt), for: workout)
    }

    @Test func Watchから記録したセットがappleWatch経路で履歴に残る() async throws {
        let dependencies = try makeDependencies()
        let workout = try await startBench(dependencies)
        let command = log(workout)

        let receipts = await makeProcessor(dependencies).enqueue([command]).value
        let finished = try await dependencies.finishWorkout.execute()

        #expect(receipts == [WatchReceipt(commandID: command.id, failure: nil)])
        let last = try #require(await dependencies.getWorkout.execute(id: finished.id)?.lastCompletedSet?.set)
        #expect(last.source == .appleWatch)
        #expect(last.weightKg == 62.5)
        #expect(last.reps == 8)
        #expect(last.completedAt == command.issuedAt)
    }

    @Test func 同じ命令が続けて届いても同時に届いても1回だけ記録する() async throws {
        let dependencies = try makeDependencies()
        let workout = try await startBench(dependencies)
        let processor = makeProcessor(dependencies)
        let command = log(workout)

        let tasks = (0..<5).map { _ in processor.enqueue([command]) }
        for task in tasks {
            #expect(await task.value == [WatchReceipt(commandID: command.id, failure: nil)])
        }

        #expect(try await dependencies.getActiveWorkout.execute()?.completedSetCount == 2)
        #expect(!processor.isRunning)
    }

    @Test func アプリを起動し直した後に再送されても記録しない() async throws {
        let dependencies = try makeDependencies()
        let workout = try await startBench(dependencies)
        // 取り消した後に再送が届いても、取り消したセットが復活してはいけない。
        let logged = log(workout)
        let commands = [logged, undo(logged, for: workout)]
        _ = await makeProcessor(dependencies).enqueue(commands).value

        let receipts = await makeProcessor(dependencies).enqueue(commands).value

        #expect(receipts.map(\.commandID) == commands.map(\.id))
        #expect(try await dependencies.getActiveWorkout.execute()?.completedSetCount == 1)
    }

    @Test func 控えを残す前に止まっても再送で二重に記録しない() async throws {
        let dependencies = try makeDependencies()
        let workout = try await startBench(dependencies)
        let command = log(workout)
        try await WatchCommandHandler(dependencies).execute(command)

        let receipts = await makeProcessor(dependencies).enqueue([command]).value

        #expect(receipts == [WatchReceipt(commandID: command.id, failure: nil)])
        #expect(try await dependencies.getActiveWorkout.execute()?.completedSetCount == 2)
    }

    @Test func 控えを残す前に止まっても再送で別のセットまで取り消さない() async throws {
        let dependencies = try makeDependencies()
        let workout = try await startBench(dependencies)
        let logged = log(workout)
        let undone = undo(logged, for: workout)
        for command in [logged, undone] { try await WatchCommandHandler(dependencies).execute(command) }

        let receipts = await makeProcessor(dependencies).enqueue([undone]).value

        // もう取り消されているのは望んだ状態なので、失敗として知らせない。
        #expect(receipts == [WatchReceipt(commandID: undone.id, failure: nil)])
        #expect(try await dependencies.getActiveWorkout.execute()?.completedSetCount == 1)
    }

    /// Watch の時計が少し進んでいて、iPhone の今より後の時刻が届いた場合。
    @Test func 進んだ時計の記録も再送で二重にせず取り消せる() async throws {
        let dependencies = try makeDependencies()
        let workout = try await startBench(dependencies)
        let current = log(workout)
        let logged = WatchCommand(
            id: UUID(), issuedAt: current.issuedAt.addingTimeInterval(3600), workoutID: workout.id, action: current.action
        )
        try await WatchCommandHandler(dependencies).execute(logged)
        let processor = makeProcessor(dependencies)

        _ = await processor.enqueue([logged]).value
        #expect(try await dependencies.getActiveWorkout.execute()?.completedSetCount == 2)

        _ = await processor.enqueue([undo(logged, for: workout)]).value
        #expect(try await dependencies.getActiveWorkout.execute()?.completedSetCount == 1)
    }

    @Test func 届いた順に実行する() async throws {
        let workout = Workout.fixture()
        let executed = Mutex<[UUID]>([])
        let processor = WatchCommandProcessor(ledger: WatchCommandLedger(suiteName: suiteName)) { command in
            // 先の命令ほど時間がかかっても、後の命令に追い越させない。
            let count = executed.withLock { $0.count }
            try await Task.sleep(for: .milliseconds(count == 0 ? 50 : 1))
            executed.withLock { $0.append(command.id) }
        }
        let commands = (0..<5).map { _ in command(.skipRest, for: workout) }

        for task in commands.map({ processor.enqueue([$0]) }) { _ = await task.value }

        #expect(executed.withLock { $0 } == commands.map(\.id))
    }

    @Test func 圏外の間の記録と取り消しをまとめて反映する() async throws {
        let dependencies = try makeDependencies()
        let workout = try await startBench(dependencies)
        let mistaken = log(workout, weightKg: 70, reps: 1)
        let commands = [
            log(workout, weightKg: 60, reps: 9),
            mistaken,
            undo(mistaken, for: workout),
            log(workout, weightKg: 60, reps: 9),
        ]
        // 記録と取り消しの命令は作った順に時刻が進まないといけない。
        try #require(mistaken.issuedAt < commands[2].issuedAt)

        _ = await makeProcessor(dependencies).enqueue(commands).value

        let active = try #require(await dependencies.getActiveWorkout.execute())
        #expect(active.exercises[0].completedSets.map(\.reps) == [10, 9, 9])
        #expect(active.lastCompletedSet?.set.completedAt == commands[3].issuedAt)
    }

    @Test func iPhoneで終了した後に届いた記録も履歴に入る() async throws {
        let dependencies = try makeDependencies()
        let workout = try await startBench(dependencies)
        let command = log(workout)
        let finished = try await dependencies.finishWorkout.execute()

        let receipts = await makeProcessor(dependencies).enqueue([command]).value

        #expect(receipts.map(\.failure) == [nil])
        #expect(try await dependencies.getWorkout.execute(id: finished.id)?.completedSetCount == 2)
        #expect(try await dependencies.getActiveWorkout.execute() == nil)
    }

    @Test func 反映できなければ理由を返し再送にも同じ理由を返す() async throws {
        let dependencies = try makeDependencies()
        let workout = try await startBench(dependencies)
        _ = try await dependencies.finishWorkout.execute()
        let command = log(workout)
        let processor = makeProcessor(dependencies)

        let failure = try #require(await processor.enqueue([command]).value.first?.failure)

        #expect(failure.contains("ベンチプレス"))
        #expect(failure.contains(String(localized: WorkoutError.workoutEnded.localizedStringResource)))
        #expect(await processor.enqueue([command]).value.first?.failure == failure)
    }

    @Test func 範囲外の値は理由を返して記録しない() async throws {
        let dependencies = try makeDependencies()
        let workout = try await startBench(dependencies)

        let receipts = await makeProcessor(dependencies).enqueue([log(workout, weightKg: -1)]).value

        #expect(receipts.first?.failure?.contains(String(localized: WorkoutError.invalidWeight.localizedStringResource)) == true)
        #expect(try await dependencies.getActiveWorkout.execute()?.completedSetCount == 1)
    }

    @Test func 保存に失敗したら受領を返さず後ろの命令も実行しない() async throws {
        let workout = Workout.fixture()
        let shouldFail = Mutex(true)
        let executed = Mutex<[UUID]>([])
        let processor = WatchCommandProcessor(ledger: WatchCommandLedger(suiteName: suiteName)) { command in
            if shouldFail.withLock({ $0 }) { throw SaveError() }
            executed.withLock { $0.append(command.id) }
        }
        let logged = log(workout)
        let commands = [logged, undo(logged, for: workout)]

        #expect(await processor.enqueue(commands).value.isEmpty)
        #expect(executed.withLock { $0 }.isEmpty)

        shouldFail.withLock { $0 = false }
        #expect(await processor.enqueue(commands).value.count == 2)
        #expect(executed.withLock { $0 } == commands.map(\.id))
    }

    @Test func 途中で保存に失敗したら手前の受領だけを返し続きから再開する() async throws {
        let workout = Workout.fixture()
        let commands = (0..<3).map { _ in log(workout) }
        let failing = Mutex<UUID?>(commands[1].id)
        let executed = Mutex<[UUID]>([])
        let processor = WatchCommandProcessor(ledger: WatchCommandLedger(suiteName: suiteName)) { command in
            if failing.withLock({ $0 }) == command.id { throw SaveError() }
            executed.withLock { $0.append(command.id) }
        }

        #expect(await processor.enqueue(commands).value.map(\.commandID) == [commands[0].id])

        failing.withLock { $0 = nil }
        #expect(await processor.enqueue(commands).value.map(\.commandID) == commands.map(\.id))
        #expect(executed.withLock { $0 } == commands.map(\.id))
    }

    /// 記録と取り消しは二度実行しても結果が変わらないため、重複を弾けているかは延長で確かめる。
    @Test func 同じ延長が何度届いても起動し直しても30秒しか延びない() async throws {
        let dependencies = try makeDependencies()
        let workout = try await startBench(dependencies)
        let before = try #require(await dependencies.getActiveWorkout.execute()?.rest)
        let extend = command(.extendRest, for: workout)
        let processor = makeProcessor(dependencies)

        let tasks = (0..<2).map { _ in processor.enqueue([extend]) }
        for task in tasks { _ = await task.value }
        _ = await makeProcessor(dependencies).enqueue([extend]).value

        let after = try #require(await dependencies.getActiveWorkout.execute()?.rest)
        #expect(after.endsAt == before.endsAt.addingTimeInterval(30))
    }

    /// 圏外で1件ずつ増えるたびに預けた分が、続けて届く。
    @Test func 預けた記録の保存に失敗したら後の取り消しも実行しない() async {
        let workout = Workout.fixture()
        let logged = log(workout)
        let undone = undo(logged, for: workout)
        let executed = Mutex<[UUID]>([])
        let processor = WatchCommandProcessor(ledger: WatchCommandLedger(suiteName: suiteName)) { command in
            if command.id == logged.id { throw SaveError() }
            executed.withLock { $0.append(command.id) }
        }
        let first = WatchCommandQueue().appending(logged)
        let second = first.markingHandedOver([logged.id]).appending(undone)

        for batch in [first.handOverBatch, second.handOverBatch] { _ = await processor.enqueue(batch).value }

        #expect(executed.withLock { $0 }.isEmpty)
    }

    @Test func 休憩の延長とスキップがiPhoneの休憩に反映される() async throws {
        let dependencies = try makeDependencies()
        let workout = try await startBench(dependencies)
        let endsAt = try #require(workout.rest?.endsAt)
        let processor = makeProcessor(dependencies)

        _ = await processor.enqueue([command(.extendRest, for: workout)]).value
        #expect(try await dependencies.getActiveWorkout.execute()?.rest?.endsAt == endsAt.addingTimeInterval(30))

        _ = await processor.enqueue([command(.skipRest, for: workout)]).value
        #expect(try await dependencies.getActiveWorkout.execute()?.rest == nil)

        // もう終わっている休憩のスキップは、望んだ状態なので失敗にしない。
        #expect(await processor.enqueue([command(.skipRest, for: workout)]).value.first?.failure == nil)
        #expect(await processor.enqueue([command(.extendRest, for: workout)]).value.first?.failure != nil)
    }

    @Test func 休憩タイマーがオフならWatchで記録しても休憩を始めない() async throws {
        let dependencies = try makeDependencies(restTimerEnabled: false)
        let workout = try await startBench(dependencies)

        _ = await makeProcessor(dependencies).enqueue([log(workout), log(workout)]).value

        let active = try #require(await dependencies.getActiveWorkout.execute())
        #expect(active.completedSetCount == 3)
        #expect(active.rest == nil)
    }

    @Test func 控えは上限を超えたら古いものから忘れる() {
        let ledger = WatchCommandLedger(suiteName: suiteName)
        let receipts = (0...WatchCommandLedger.limit).map { _ in WatchReceipt(commandID: UUID(), failure: nil) }
        receipts.forEach(ledger.record)

        #expect(ledger.receipt(for: receipts[0].commandID) == nil)
        #expect(ledger.receipt(for: receipts[1].commandID) != nil)
        #expect(ledger.recent == Array(receipts.suffix(WatchCommandLedger.recentLimit)))
    }
}
