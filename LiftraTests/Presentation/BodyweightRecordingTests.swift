import Foundation
import Testing
@testable import Liftra

/// 回数のみの種目は重量を空けて自重として記録でき、kg を入れれば荷重として残る（Issue #111）。
@MainActor
struct BodyweightRecordingTests {
    private func makeSUT() throws -> (ActiveWorkoutViewModel, AppDependencies) {
        let dependencies = AppDependencies(
            container: try LiftraModelContainer.make(inMemory: true),
            goals: InMemoryTrainingGoalRepository(),
            builtIns: StubBuiltInExerciseSource(exercises: [.benchPress, .pushUp, .pullUp]),
            languageCode: "ja",
            defaultWorkoutName: "トレーニング",
            now: SteppingClock().now
        )
        return (ActiveWorkoutViewModel(dependencies: dependencies, languageCode: "ja"), dependencies)
    }

    private func started(with exercise: Exercise) async throws -> (ActiveWorkoutViewModel, AppDependencies) {
        let (viewModel, dependencies) = try makeSUT()
        await viewModel.load()
        await viewModel.addExercise(exercise)
        return (viewModel, dependencies)
    }

    private func firstSet(_ viewModel: ActiveWorkoutViewModel) throws -> WorkoutSet {
        try #require(viewModel.exercises.first?.sets.first)
    }

    @Test func 回数のみの種目は重量欄が空でも回数だけで記録できまとめと履歴に残る() async throws {
        let (viewModel, dependencies) = try await started(with: .pushUp)

        await viewModel.complete(try firstSet(viewModel), weightText: " ", repsText: "20")

        let set = try firstSet(viewModel)
        #expect(viewModel.errorMessage == nil)
        #expect(set.completedAt != nil)
        #expect(set.weightKg == nil)
        #expect(set.reps == 20)
        await viewModel.finish()
        #expect(viewModel.summary?.setCount == 1)
        let history = try await dependencies.getCompletedWorkouts.execute(before: .distantFuture)
        let logged = try #require(history.first?.exercises.first?.sets.first)
        #expect(logged.weightKg == nil)
        #expect(logged.reps == 20)
    }

    @Test func 回数のみの種目でもkgを入れれば荷重として残る() async throws {
        let (viewModel, _) = try await started(with: .pushUp)

        await viewModel.complete(try firstSet(viewModel), weightText: "10", repsText: "12")

        let set = try firstSet(viewModel)
        #expect(set.completedAt != nil)
        #expect(set.weightKg == 10)
        #expect(set.reps == 12)
    }

    @Test func 回数のみの種目でも数字として読めない重量は記録しない() async throws {
        let (viewModel, _) = try await started(with: .pushUp)

        await viewModel.complete(try firstSet(viewModel), weightText: "abc", repsText: "12")

        #expect(viewModel.workout?.completedSetCount == 0)
        #expect(viewModel.errorMessage != nil)
    }

    @Test func 回数のみの種目でも回数が空なら記録しない() async throws {
        let (viewModel, _) = try await started(with: .pushUp)

        await viewModel.complete(try firstSet(viewModel), weightText: "", repsText: "")

        #expect(viewModel.workout?.completedSetCount == 0)
        #expect(viewModel.errorMessage != nil)
    }

    @Test func 重量と回数の種目は今までどおり重量が空では記録しない() async throws {
        let (viewModel, _) = try await started(with: .pullUp)

        await viewModel.complete(try firstSet(viewModel), weightText: "", repsText: "8")

        #expect(viewModel.workout?.completedSetCount == 0)
        #expect(viewModel.errorMessage == "Enter the weight and reps as numbers.")
        #expect(!viewModel.allowsBodyweight(try #require(viewModel.exercises.first)))
    }

    @Test func 下部バーでは回数のみの種目は回数だけで記録できる() async throws {
        let (viewModel, _) = try await started(with: .pushUp)
        #expect(viewModel.nextSetAllowsBodyweight)
        #expect(!viewModel.canRecordNext)

        await viewModel.adjustNextReps(by: 15)
        #expect(viewModel.canRecordNext)
        await viewModel.recordNext()

        let completed = try #require(viewModel.exercises.first?.completedSets.first)
        #expect(completed.weightKg == nil)
        #expect(completed.reps == 15)
        #expect(viewModel.errorMessage == nil)
    }

    @Test func 下部バーでは重量と回数の種目は回数だけでは記録できない() async throws {
        let (viewModel, _) = try await started(with: .pullUp)
        await viewModel.adjustNextReps(by: 8)

        #expect(!viewModel.nextSetAllowsBodyweight)
        #expect(!viewModel.canRecordNext)
        await viewModel.recordNext()

        #expect(viewModel.exercises.first?.completedSets.isEmpty == true)
    }

    @Test func 下部バーで入れた荷重は空にして自重へ戻せる() async throws {
        let (viewModel, _) = try await started(with: .pushUp)
        await viewModel.setNextWeight("10")
        #expect(viewModel.workout?.nextSet?.set.weightKg == 10)

        await viewModel.setNextWeight("")

        #expect(viewModel.workout?.nextSet?.set.weightKg == nil)
        #expect(viewModel.errorMessage == nil)
    }

    @Test func 重量と回数の種目では下部バーの重量を空にできない() async throws {
        let (viewModel, _) = try await started(with: .pullUp)
        await viewModel.setNextWeight("10")

        await viewModel.setNextWeight("")

        #expect(viewModel.workout?.nextSet?.set.weightKg == 10)
        #expect(viewModel.errorMessage != nil)
    }

    @Test func 記録済みのセットの重量を空にできるのは回数のみの種目だけ() async throws {
        let (viewModel, _) = try await started(with: .pullUp)
        await viewModel.complete(try firstSet(viewModel), weightText: "10", repsText: "8")
        await viewModel.addExercise(.pushUp)
        let pushUpSet = try #require(viewModel.exercises.last?.sets.first)
        await viewModel.complete(pushUpSet, weightText: "10", repsText: "20")

        await viewModel.updateValues(try firstSet(viewModel), weightText: "", repsText: "8")
        #expect(try firstSet(viewModel).weightKg == 10)
        #expect(viewModel.errorMessage != nil)
        viewModel.errorMessage = nil

        let completedPushUp = try #require(viewModel.exercises.last?.sets.first)
        await viewModel.updateValues(completedPushUp, weightText: "", repsText: "20")
        #expect(viewModel.exercises.last?.sets.first?.weightKg == nil)
        #expect(viewModel.exercises.last?.sets.first?.completedAt != nil)
        #expect(viewModel.errorMessage == nil)
    }

    @Test func 記録中に回数のみへ切り替えると回数だけで記録でき種目の設定にも残る() async throws {
        let (viewModel, dependencies) = try await started(with: .pullUp)
        let exercise = try #require(viewModel.exercises.first)

        await viewModel.setTrackingType(.repsOnly, for: exercise)
        await viewModel.complete(try firstSet(viewModel), weightText: "", repsText: "10")

        #expect(try firstSet(viewModel).completedAt != nil)
        #expect(try firstSet(viewModel).weightKg == nil)
        let stored = try await dependencies.getExercises.all().first { $0.masterKey == Exercise.pullUp.masterKey }
        #expect(stored?.trackingType == .repsOnly)
    }

    @Test func 自重で記録した後に重量と回数へ切り替えても空のまま回数を直せる() async throws {
        let (viewModel, _) = try await started(with: .pushUp)
        await viewModel.complete(try firstSet(viewModel), weightText: "", repsText: "20")
        await viewModel.setTrackingType(.weightAndReps, for: try #require(viewModel.exercises.first))

        await viewModel.updateValues(try firstSet(viewModel), weightText: "", repsText: "22")

        #expect(viewModel.errorMessage == nil)
        #expect(try firstSet(viewModel).reps == 22)
        #expect(try firstSet(viewModel).weightKg == nil)
        #expect(try firstSet(viewModel).completedAt != nil)
    }

    @Test func 記録中に重量と回数へ戻すと重量が必須に戻る() async throws {
        let (viewModel, _) = try await started(with: .pushUp)
        await viewModel.adjustNextReps(by: 10)
        #expect(viewModel.canRecordNext)

        await viewModel.setTrackingType(.weightAndReps, for: try #require(viewModel.exercises.first))
        #expect(!viewModel.canRecordNext)
        #expect(!viewModel.nextSetAllowsBodyweight)
        await viewModel.complete(try firstSet(viewModel), weightText: "", repsText: "10")

        #expect(viewModel.workout?.completedSetCount == 0)
        #expect(viewModel.errorMessage == "Enter the weight and reps as numbers.")
    }

    @Test func 回数のみの種目は荷重を下げきると0kgではなく自重に戻る() async throws {
        let (viewModel, _) = try await started(with: .pushUp)
        await viewModel.adjustNextWeight(by: 1)
        #expect(viewModel.workout?.nextSet?.set.weightKg == 2.5)

        await viewModel.adjustNextWeight(by: -1)

        #expect(viewModel.workout?.nextSet?.set.weightKg == nil)
    }

    @Test func 重量と回数の種目は今までどおり0kgまで下げられる() async throws {
        let (viewModel, _) = try await started(with: .pullUp)
        await viewModel.adjustNextWeight(by: 1)

        await viewModel.adjustNextWeight(by: -2)

        #expect(viewModel.workout?.nextSet?.set.weightKg == 0)
    }

    @Test func 記録中に作った種目は選んだ記録方式で作られる() async throws {
        let (viewModel, dependencies) = try makeSUT()
        await viewModel.load()

        let failure = await viewModel.createAndChoose(
            name: "リングディップ", equipment: .bodyweight, trackingType: .repsOnly, targets: []
        )

        #expect(failure == nil)
        let created = try #require(try await dependencies.getExercises.all().first { $0.displayName(languageCode: "ja") == "リングディップ" })
        #expect(created.trackingType == .repsOnly)
        #expect(viewModel.allowsBodyweight(try #require(viewModel.exercises.first)))
    }

    /// 前回の荷重 10kg × 12 で3セットを組んだ状態。
    private func startedWithLoad(_ exercise: Exercise) async throws -> ActiveWorkoutViewModel {
        let (viewModel, _) = try await started(with: exercise)
        let workoutExercise = try #require(viewModel.exercises.first)
        await viewModel.addSet(to: workoutExercise)
        await viewModel.addSet(to: workoutExercise)
        for set in try #require(viewModel.exercises.first?.sets) {
            await viewModel.updateValues(set, weightText: "10", repsText: "12")
        }
        #expect(viewModel.exercises.first?.sets.map(\.weightKg) == [10, 10, 10])
        return viewModel
    }

    @Test func 回数のみの種目で表の重量を空にして離れてから完了しても後ろの荷重の予定が自重にそろう() async throws {
        let viewModel = try await startedWithLoad(.pushUp)

        await viewModel.updateValues(try firstSet(viewModel), weightText: "", repsText: "12")
        await viewModel.complete(try firstSet(viewModel), weightText: "", repsText: "12")

        #expect(viewModel.exercises.first?.sets.map(\.weightKg) == [nil, nil, nil])
        #expect(try firstSet(viewModel).completedAt != nil)
    }

    @Test func 下部バーのマイナスで自重に戻すと後ろの荷重の予定も自重にそろう() async throws {
        let viewModel = try await startedWithLoad(.pushUp)

        await viewModel.adjustNextWeight(by: -4)

        #expect(viewModel.exercises.first?.sets.map(\.weightKg) == [nil, nil, nil])
    }

    @Test func 下部バーの入力で空にして自重に戻すと後ろの荷重の予定も自重にそろう() async throws {
        let viewModel = try await startedWithLoad(.pushUp)

        await viewModel.setNextWeight("")

        #expect(viewModel.exercises.first?.sets.map(\.weightKg) == [nil, nil, nil])
    }

    @Test func 重量と回数の種目で重量を空にしても後ろの予定は変えない() async throws {
        let viewModel = try await startedWithLoad(.pullUp)

        await viewModel.updateValues(try firstSet(viewModel), weightText: "", repsText: "12")

        #expect(viewModel.exercises.first?.sets.map(\.weightKg) == [nil, 10, 10])
    }

    @Test func 回数のみの種目で0kgと打つと自重として残る() async throws {
        let viewModel = try await startedWithLoad(.pushUp)

        await viewModel.updateValues(try firstSet(viewModel), weightText: "0", repsText: "12")
        #expect(viewModel.exercises.first?.sets.map(\.weightKg) == [nil, nil, nil])

        await viewModel.complete(try firstSet(viewModel), weightText: "0", repsText: "12")
        #expect(try firstSet(viewModel).weightKg == nil)
        #expect(try firstSet(viewModel).completedAt != nil)

        await viewModel.setNextWeight("10")
        await viewModel.setNextWeight("0")
        #expect(viewModel.workout?.nextSet?.set.weightKg == nil)
        #expect(viewModel.errorMessage == nil)
    }

    @Test func 重量と回数の種目の0kgは今までどおり0kgで残る() async throws {
        let (viewModel, _) = try await started(with: .pullUp)

        await viewModel.setNextWeight("0")
        #expect(viewModel.workout?.nextSet?.set.weightKg == 0)

        await viewModel.complete(try firstSet(viewModel), weightText: "0", repsText: "8")
        #expect(try firstSet(viewModel).weightKg == 0)
        #expect(try firstSet(viewModel).completedAt != nil)
    }

    @Test func 前回が自重のセットでも前回の回数が出る() async throws {
        let (viewModel, dependencies) = try makeSUT()
        let pushUp = try #require(try await dependencies.getExercises.all().first { $0.masterKey == Exercise.pushUp.masterKey })
        _ = try await dependencies.logSet.execute(
            exerciseID: pushUp.id,
            input: SetInput(weightKg: nil, reps: 20, source: .manual)
        )
        _ = try await dependencies.finishWorkout.execute()
        await viewModel.load()

        await viewModel.addExercise(pushUp)

        let previous = try #require(viewModel.previousOfNextSet)
        #expect(previous.weightKg == nil)
        #expect(previous.reps == 20)
        #expect(try firstSet(viewModel).reps == 20)
        #expect(try firstSet(viewModel).weightKg == nil)
    }
}

@MainActor
struct BodyweightLibraryTests {
    private func makeSUT(changes: @escaping @MainActor () -> Void = {}) throws -> (ExerciseLibraryViewModel, AppDependencies) {
        let dependencies = AppDependencies(
            container: try LiftraModelContainer.make(inMemory: true),
            goals: InMemoryTrainingGoalRepository(),
            builtIns: StubBuiltInExerciseSource(exercises: [.pushUp]),
            languageCode: "ja"
        )
        return (ExerciseLibraryViewModel(dependencies: dependencies, languageCode: "ja", onExercisesChanged: changes), dependencies)
    }

    @Test func 種目タブで作った種目は選んだ記録方式で作られる() async throws {
        let (viewModel, _) = try makeSUT()
        await viewModel.load()

        let failure = await viewModel.create(name: "ディクラインプッシュアップ", trackingType: .repsOnly, targets: [])

        #expect(failure == nil)
        #expect(viewModel.exercises.first { $0.isCustom }?.trackingType == .repsOnly)
    }

    @Test func 同じ記録方式を保存しても変更を知らせない() async throws {
        var changes = 0
        let (viewModel, _) = try makeSUT { changes += 1 }
        await viewModel.load()
        let pushUp = try #require(viewModel.exercises.first)

        let outcome = await viewModel.saveTrackingType(.repsOnly, for: pushUp)

        #expect(outcome == .unchanged)
        #expect(changes == 0)
    }

    @Test func 無い種目の記録方式は保存されず詳細画面が元に戻せると分かる() async throws {
        var changes = 0
        let (viewModel, _) = try makeSUT { changes += 1 }
        await viewModel.load()

        let outcome = await viewModel.saveTrackingType(.weightAndReps, for: .fixture(ja: "存在しない", trackingType: .repsOnly))

        #expect(outcome == .unchanged)
        #expect(changes == 0)
    }
}

struct BodyweightWatchSnapshotTests {
    private let date = FixedClock.date

    @Test func 前回が自重なら時計の前回の文言は回数だけでkgを含まない() throws {
        let (last, _) = try Workout.start(name: "前回", at: date).loggingSet(
            SetInput(weightKg: nil, reps: 20, source: .manual), for: .pushUp, languageCode: "ja", at: date
        )
        let previous = try #require(PreviousRecord(workout: try last.finished(at: date), exerciseID: Exercise.pushUp.id))
        var workout = Workout.start(name: "今日", at: date)
        (workout, _) = try workout.addingExercise(.pushUp, languageCode: "ja")
        workout = try workout.applying(.addSet(workoutExerciseID: workout.exercises[0].id), at: date)

        let session = try #require(
            WatchSnapshotBuilder.snapshot(for: workout, previous: [Exercise.pushUp.id: previous], now: date).session
        )

        let text = try #require(session.upcoming.first?.previousText)
        #expect(text == String(localized: SetMessages.previous(weightKg: nil, reps: 20)))
        #expect(!text.contains("kg"))
    }
}

struct BodyweightSetDomainTests {
    private let date = FixedClock.date

    /// 前回 10kg で組んだ腕立て伏せの予定3セット。
    private func plannedWithLoad() throws -> Workout {
        var workout = Workout.start(name: "W", at: date)
        (workout, _) = try workout.addingExercise(.pushUp, languageCode: "ja")
        let exerciseID = try #require(workout.exercises.first?.id)
        for _ in 0..<3 {
            workout = try workout.applying(.addSet(workoutExerciseID: exerciseID), at: date)
        }
        for set in workout.exercises[0].sets {
            workout = try workout.applying(.updateSet(setID: set.id, weightKg: 10, reps: 12), at: date)
        }
        return workout
    }

    @Test func 荷重の予定を自重で完了すると後ろの同じ荷重の予定も自重にそろう() throws {
        var workout = try plannedWithLoad()
        let first = workout.exercises[0].sets[0]

        workout = try workout.applying(.completeSet(setID: first.id, weightKg: nil, reps: 12, source: .manual), at: date)

        #expect(workout.exercises[0].sets.map(\.weightKg) == [nil, nil, nil])
    }

    @Test func 荷重の予定を自重で記録すると後ろの同じ荷重の予定も自重にそろう() throws {
        let workout = try plannedWithLoad()
        let exerciseID = workout.exercises[0].id

        let (logged, _) = try workout.appendingSet(
            SetInput(weightKg: nil, reps: 12, source: .manual), to: exerciseID, at: date
        )

        #expect(logged.exercises[0].sets.map(\.weightKg) == [nil, nil, nil])
        #expect(logged.exercises[0].sets[0].completedAt != nil)
    }

    @Test func 自重で記録した後に足す予定は前回の荷重ではなく今日の自重を引き継ぐ() throws {
        var last = Workout.start(name: "前回", at: date)
        for _ in 0..<2 {
            (last, _) = try last.loggingSet(
                SetInput(weightKg: 10, reps: 12, source: .manual), for: .pushUp, languageCode: "ja", at: date
            )
        }
        let previous = try #require(PreviousRecord(workout: try last.finished(at: date), exerciseID: Exercise.pushUp.id))
        var (workout, logged) = try Workout.start(name: "今日", at: date).loggingSet(
            SetInput(weightKg: nil, reps: 15, source: .manual), for: .pushUp, languageCode: "ja", at: date
        )

        workout = try workout.applying(.addSet(workoutExerciseID: logged.workoutExerciseID), previous: previous, at: date)

        let added = try #require(workout.exercises[0].sets.last)
        #expect(added.completedAt == nil)
        #expect(added.weightKg == nil)
        #expect(added.reps == 15)
    }

    @Test func 自重で記録し後ろの予定が自重にそろった後に足す予定も前回の荷重を入れない() throws {
        var last = Workout.start(name: "前回", at: date)
        for _ in 0..<4 {
            (last, _) = try last.loggingSet(
                SetInput(weightKg: 10, reps: 12, source: .manual), for: .pushUp, languageCode: "ja", at: date
            )
        }
        let previous = try #require(PreviousRecord(workout: try last.finished(at: date), exerciseID: Exercise.pushUp.id))
        var workout = try plannedWithLoad()
        let first = workout.exercises[0].sets[0]
        workout = try workout.applying(.completeSet(setID: first.id, weightKg: nil, reps: 12, source: .manual), at: date)

        workout = try workout.applying(.addSet(workoutExerciseID: workout.exercises[0].id), previous: previous, at: date)

        #expect(workout.exercises[0].sets.map(\.weightKg) == [nil, nil, nil, nil])
    }

    @Test func 自重にそろえるのは記録前の同じ重さの本番の予定だけ() throws {
        var workout = try plannedWithLoad()
        let exerciseID = workout.exercises[0].id
        for _ in 0..<3 {
            workout = try workout.applying(.addSet(workoutExerciseID: exerciseID), at: date)
        }
        let sets = workout.exercises[0].sets
        workout = try workout.applying(.setType(setID: sets[1].id, type: .warmup), at: date)
        workout = try workout.applying(.setType(setID: sets[2].id, type: .dropSet), at: date)
        workout = try workout.applying(.completeSet(setID: sets[3].id, weightKg: 10, reps: 12, source: .manual), at: date)
        workout = try workout.applying(.updateSet(setID: sets[5].id, weightKg: 12.5, reps: 10), at: date)
        let original = workout.exercises[0].sets[0]

        let carried = workout.carryingForward(weightKg: nil, from: original)

        // 0: 元のセット（このメソッドは変えない） 1: ウォームアップ 2: ドロップセット 3: 完了済み 4: 同じ重さの予定 5: 重さを変えた予定
        #expect(carried.exercises[0].sets.map(\.weightKg) == [10, 10, 10, 10, nil, 12.5])
    }

    @Test func 完了済みのセットを自重にしても回数は空にできない() throws {
        var workout = try plannedWithLoad()
        let first = workout.exercises[0].sets[0]
        workout = try workout.applying(.completeSet(setID: first.id, weightKg: 10, reps: 12, source: .manual), at: date)

        let bodyweight = try workout.applying(.useBodyweight(setID: first.id, reps: 12), at: date)

        #expect(bodyweight.exercises[0].sets[0].weightKg == nil)
        #expect(bodyweight.exercises[0].sets.dropFirst().map(\.weightKg) == [10, 10])
        #expect(throws: WorkoutError.invalidReps) {
            try workout.applying(.useBodyweight(setID: first.id, reps: nil), at: date)
        }
    }

    @Test func 未入力の予定のあとに足す予定は今までどおり前回に従う() throws {
        var last = Workout.start(name: "前回", at: date)
        for (weight, reps) in [(10.0, 12), (12.5, 10)] {
            (last, _) = try last.loggingSet(
                SetInput(weightKg: weight, reps: reps, source: .manual), for: .pushUp, languageCode: "ja", at: date
            )
        }
        let previous = try #require(PreviousRecord(workout: try last.finished(at: date), exerciseID: Exercise.pushUp.id))
        var workout = Workout.start(name: "今日", at: date)
        (workout, _) = try workout.addingExercise(.pushUp, languageCode: "ja")
        let exerciseID = workout.exercises[0].id
        workout = try workout.applying(.addSet(workoutExerciseID: exerciseID), at: date)

        workout = try workout.applying(.addSet(workoutExerciseID: exerciseID), previous: previous, at: date)

        #expect(workout.exercises[0].sets.last?.weightKg == 12.5)
        #expect(workout.exercises[0].sets.last?.reps == 10)
    }

    @Test func 予定が空のセットを自重で完了しても重さを変えた後ろの予定は変えない() throws {
        var workout = Workout.start(name: "W", at: date)
        (workout, _) = try workout.addingExercise(.pushUp, languageCode: "ja")
        let exerciseID = try #require(workout.exercises.first?.id)
        workout = try workout.applying(.addSet(workoutExerciseID: exerciseID), at: date)
        workout = try workout.applying(.addSet(workoutExerciseID: exerciseID), at: date)
        let sets = workout.exercises[0].sets
        workout = try workout.applying(.updateSet(setID: sets[1].id, weightKg: 5, reps: 10), at: date)

        workout = try workout.applying(.completeSet(setID: sets[0].id, weightKg: nil, reps: 12, source: .manual), at: date)

        #expect(workout.exercises[0].sets[0].weightKg == nil)
        #expect(workout.exercises[0].sets[0].completedAt != nil)
        #expect(workout.exercises[0].sets[1].weightKg == 5)
    }

    @Test func 前回が自重のセットをもう1セット繰り返せる() throws {
        let workout = Workout.start(name: "W", at: date)
        let (logged, set) = try workout.loggingSet(
            SetInput(weightKg: nil, reps: 15, source: .manual), for: .pushUp, languageCode: "ja", at: date
        )

        let (repeated, again) = try logged.repeating(set, source: .siri, at: date.addingTimeInterval(60))

        #expect(again.set.weightKg == nil)
        #expect(again.set.reps == 15)
        #expect(repeated.completedSetCount == 2)
    }

    @Test func 範囲外の重量は自重の扱いにせず断る() {
        #expect(throws: WorkoutError.invalidWeight) {
            try SetInput(weightKg: -2.5, reps: 10, source: .manual).validated()
        }
        #expect(throws: Never.self) {
            try SetInput(weightKg: nil, reps: 10, source: .manual).validated()
        }
    }
}
