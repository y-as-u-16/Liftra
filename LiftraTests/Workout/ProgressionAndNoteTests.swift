import Foundation
import SwiftData
import Testing
@testable import Liftra

struct ProgressionSuggestionTests {
    private func record(_ sets: [(Double, Int)]) throws -> PreviousRecord {
        let workout = Workout.fixture(plan: [(.benchPress, sets)], finished: true)
        return try #require(PreviousRecord(workout: workout, exerciseID: Exercise.benchPress.id))
    }

    @Test func 本番セットがすべて1セット目の回数に届いたら刻みを足す() throws {
        let previous = try record([(75, 8), (75, 8), (75, 8)])

        #expect(previous.suggestedNextWeight(targetReps: nil, stepKg: 2.5) == 77.5)
    }

    @Test func 後半で回数が落ちたら上げない() throws {
        let previous = try record([(75, 8), (75, 8), (75, 6)])

        #expect(previous.suggestedNextWeight(targetReps: nil, stepKg: 2.5) == nil)
    }

    @Test func メニューの目標回数に届いていなければ上げない() throws {
        let previous = try record([(75, 8), (75, 8)])

        #expect(previous.suggestedNextWeight(targetReps: 10, stepKg: 2.5) == nil)
        #expect(previous.suggestedNextWeight(targetReps: 8, stepKg: 2.5) == 77.5)
    }

    @Test func 最も重いセットを基準にする() throws {
        let previous = try record([(80, 5), (70, 5)])

        #expect(previous.suggestedNextWeight(targetReps: 5, stepKg: 2.5) == 82.5)
    }

    @Test func 重量が無い自重の記録には出さない() throws {
        let previous = try record([(0, 10), (0, 10)])

        #expect(previous.suggestedNextWeight(targetReps: nil, stepKg: 2.5) == nil)
    }

    @Test func ウォームアップとドロップセットは判定に使わない() throws {
        let workout = Workout.fixture(plan: [(.benchPress, [(100, 3), (75, 8), (75, 8), (50, 5)])], finished: true)
            .settingSetType(.warmup, exercise: Exercise.benchPress.id, setIndex: 0)
            .settingSetType(.dropSet, exercise: Exercise.benchPress.id, setIndex: 3)
        let previous = try #require(PreviousRecord(workout: workout, exerciseID: Exercise.benchPress.id))

        #expect(previous.suggestedNextWeight(targetReps: nil, stepKg: 2.5) == 77.5)
    }

    @Test func 提案は重量の上限を超えない() throws {
        let previous = try record([(999, 5)])

        #expect(previous.suggestedNextWeight(targetReps: nil, stepKg: 2.5) == SetInput.weightRange.upperBound)
    }
}

@MainActor
struct ProgressionViewModelTests {
    private static let assistedPullUp = Exercise(
        id: UUID(), masterKey: "assisted_pull_up", names: ["ja": "アシスト懸垂"], aliases: [],
        muscleGroup: .back, trackingType: .assistedWeightAndReps, isCustom: false
    )

    private func makeDependencies() throws -> AppDependencies {
        AppDependencies(
            container: try LiftraModelContainer.make(inMemory: true),
            goals: InMemoryTrainingGoalRepository(),
            builtIns: StubBuiltInExerciseSource(exercises: [.benchPress, .squat, Self.assistedPullUp]),
            languageCode: "ja",
            defaultWorkoutName: "トレーニング",
            now: SteppingClock().now
        )
    }

    /// 前回 75kg×8 を2セット記録して終え、今日は同じ種目を2セット予定したところ。
    private func startAfterHittingTargets(
        _ exercise: Exercise = .benchPress,
        dependencies: AppDependencies
    ) async throws -> ActiveWorkoutViewModel {
        for _ in 0..<2 {
            _ = try await dependencies.logSet.execute(exerciseID: exercise.id, input: .fixture(weightKg: 75, reps: 8))
        }
        _ = try await dependencies.finishWorkout.execute()
        let viewModel = ActiveWorkoutViewModel(dependencies: dependencies, languageCode: "ja")
        await viewModel.load()
        await viewModel.addExercise(exercise)
        await viewModel.addSet(to: try #require(viewModel.exercises.first))
        return viewModel
    }

    @Test func 前回すべて目標に届いた種目は次の重量を提案し押すと残りのセットに入る() async throws {
        let viewModel = try await startAfterHittingTargets(dependencies: try makeDependencies())

        #expect(viewModel.suggestedWeightForNextSet == 77.5)

        await viewModel.applySuggestedWeight()

        #expect(viewModel.exercises.first?.sets.map(\.weightKg) == [77.5, 77.5])
        #expect(viewModel.suggestedWeightForNextSet == nil)
        #expect(viewModel.canUndoSuggestedWeight)
    }

    @Test func 元に戻すと前の重量に戻り提案がまた出る() async throws {
        let viewModel = try await startAfterHittingTargets(dependencies: try makeDependencies())
        await viewModel.applySuggestedWeight()

        await viewModel.undoSuggestedWeight()

        #expect(viewModel.exercises.first?.sets.map(\.weightKg) == [75, 75])
        #expect(!viewModel.canUndoSuggestedWeight)
        #expect(viewModel.suggestedWeightForNextSet == 77.5)
    }

    @Test func 提案のあとセットを記録すると元に戻すも提案も消える() async throws {
        let viewModel = try await startAfterHittingTargets(dependencies: try makeDependencies())
        await viewModel.applySuggestedWeight()

        await viewModel.recordNext()

        #expect(!viewModel.canUndoSuggestedWeight)
        #expect(viewModel.suggestedWeightForNextSet == nil)
        #expect(viewModel.exercises.first?.sets.map(\.weightKg) == [77.5, 77.5])
    }

    @Test func 提案を入れた直後に記録すると提案の重量で記録される() async throws {
        let viewModel = try await startAfterHittingTargets(dependencies: try makeDependencies())

        let apply = Task { @MainActor in await viewModel.applySuggestedWeight() }
        let record = Task { @MainActor in await viewModel.recordNext() }
        await apply.value
        await record.value

        #expect(viewModel.exercises.first?.completedSets.map(\.weightKg) == [77.5])
    }

    @Test func 今日すでに本番セットを記録した種目には提案を出さない() async throws {
        let viewModel = try await startAfterHittingTargets(dependencies: try makeDependencies())

        await viewModel.recordNext()

        #expect(viewModel.suggestedWeightForNextSet == nil)
    }

    @Test func 次のセットがすでに提案の重量なら出さない() async throws {
        let viewModel = try await startAfterHittingTargets(dependencies: try makeDependencies())

        await viewModel.fillNextSet(weight: "77.5", reps: "8")

        #expect(viewModel.workout?.nextSet?.set.weightKg == 77.5)
        #expect(viewModel.suggestedWeightForNextSet == nil)
    }

    @Test func アシスト種目には重くする提案を出さない() async throws {
        let viewModel = try await startAfterHittingTargets(Self.assistedPullUp, dependencies: try makeDependencies())

        #expect(viewModel.suggestedWeightForNextSet == nil)
    }

    @Test func 前回の記録が無い種目には提案を出さない() async throws {
        let viewModel = ActiveWorkoutViewModel(dependencies: try makeDependencies(), languageCode: "ja")
        await viewModel.load()
        await viewModel.addExercise(.squat)

        #expect(viewModel.suggestedWeightForNextSet == nil)
    }
}

struct ExerciseNoteTests {
    @Test func メモは前後の空白を落として保存し空にすると消える() async throws {
        let repository = SwiftDataExerciseRepository(
            modelContainer: try LiftraModelContainer.make(inMemory: true),
            builtIns: StubBuiltInExerciseSource(exercises: [.benchPress])
        )
        let useCase = SetExerciseNoteUseCase(repository: repository)

        try await useCase.execute("  シート 4 番 \n", exerciseID: Exercise.benchPress.id)
        #expect(try await repository.all().first?.note == "シート 4 番")
        #expect(try await repository.find(id: Exercise.benchPress.id)?.note == "シート 4 番")

        try await useCase.execute("   ", exerciseID: Exercise.benchPress.id)
        #expect(try await repository.all().first?.note == nil)
    }

    @Test func 長すぎるメモは上限で切り詰める() async throws {
        let repository = InMemoryExerciseRepository(exercises: [.benchPress])

        let saved = try await SetExerciseNoteUseCase(repository: repository)
            .execute(String(repeating: "あ", count: Exercise.maxNoteLength + 10), exerciseID: Exercise.benchPress.id)

        #expect(saved?.count == Exercise.maxNoteLength)
    }

    @Test func 同じ種目のメモが重複しても新しい方を出し保存で1行にまとめる() async throws {
        let container = try LiftraModelContainer.make(inMemory: true)
        let repository = SwiftDataExerciseRepository(
            modelContainer: container,
            builtIns: StubBuiltInExerciseSource(exercises: [.benchPress])
        )
        _ = try await repository.all()
        let context = ModelContext(container)
        context.insert(ExerciseNoteModel(exerciseID: Exercise.benchPress.id, text: "古い", updatedAt: Date(timeIntervalSince1970: 0)))
        context.insert(ExerciseNoteModel(exerciseID: Exercise.benchPress.id, text: "新しい", updatedAt: Date(timeIntervalSince1970: 100)))
        try context.save()

        #expect(try await repository.all().first?.note == "新しい")

        #expect(try await repository.setNote("更新", id: Exercise.benchPress.id))
        let rows = try ModelContext(container).fetch(FetchDescriptor<ExerciseNoteModel>())
        #expect(rows.map(\.text) == ["更新"])
    }

    @Test func 非表示にした種目もメモを保ち戻しても残る() async throws {
        let repository = SwiftDataExerciseRepository(
            modelContainer: try LiftraModelContainer.make(inMemory: true),
            builtIns: StubBuiltInExerciseSource(exercises: [.benchPress])
        )
        #expect(try await repository.setNote("ベルトを巻く", id: Exercise.benchPress.id))

        #expect(try await repository.setArchived(true, id: Exercise.benchPress.id))
        #expect(try await repository.archived().first?.note == "ベルトを巻く")
        #expect(try await repository.find(ids: [Exercise.benchPress.id]).first?.note == "ベルトを巻く")

        #expect(try await repository.setArchived(false, id: Exercise.benchPress.id))
        #expect(try await repository.all().first?.note == "ベルトを巻く")
    }

    @Test func 同じメモを保存し直しても変更なしを返す() async throws {
        let repository = SwiftDataExerciseRepository(
            modelContainer: try LiftraModelContainer.make(inMemory: true),
            builtIns: StubBuiltInExerciseSource(exercises: [.benchPress])
        )

        #expect(try await repository.setNote("x", id: Exercise.benchPress.id))
        #expect(try await !repository.setNote("x", id: Exercise.benchPress.id))
        #expect(try await !repository.setNote(nil, id: Exercise.squat.id))
    }

    @MainActor
    @Test func 種目一覧でメモを保存するとすぐ一覧に映る() async throws {
        let dependencies = AppDependencies(
            container: try LiftraModelContainer.make(inMemory: true),
            goals: InMemoryTrainingGoalRepository(),
            builtIns: StubBuiltInExerciseSource(exercises: [.benchPress]),
            languageCode: "ja",
            defaultWorkoutName: "トレーニング",
            now: SteppingClock().now
        )
        var changeCount = 0
        let viewModel = ExerciseLibraryViewModel(dependencies: dependencies, languageCode: "ja") { changeCount += 1 }
        await viewModel.load()
        let bench = try #require(viewModel.exercises.first)

        await viewModel.saveNote("  グリップ広め ", for: bench)
        #expect(viewModel.exercises.first?.note == "グリップ広め")
        #expect(changeCount == 1)

        await viewModel.saveNote("グリップ広め", for: try #require(viewModel.exercises.first))
        #expect(changeCount == 1)
    }

    @Test func 無い種目にはメモを付けない() async throws {
        let repository = SwiftDataExerciseRepository(
            modelContainer: try LiftraModelContainer.make(inMemory: true),
            builtIns: StubBuiltInExerciseSource(exercises: [.benchPress])
        )

        #expect(try await !repository.setNote("x", id: UUID()))
    }

    @Test func V2で保存したストアを今の版で開いても種目が残りメモを付けられる() async throws {
        let directory = FileManager.default.temporaryDirectory.appending(path: "LiftraMigration-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appending(path: "Liftra.store")
        try saveExerciseWithSchemaV2(Exercise.benchPress, at: url)

        let repository = SwiftDataExerciseRepository(
            modelContainer: try LiftraModelContainer.make(url: url),
            builtIns: StubBuiltInExerciseSource(exercises: [])
        )

        #expect(try await repository.all().map(\.id) == [Exercise.benchPress.id])
        #expect(try await repository.setNote("グリップは広め", id: Exercise.benchPress.id))
        #expect(try await repository.all().first?.note == "グリップは広め")
    }

    private func saveExerciseWithSchemaV2(_ exercise: Exercise, at url: URL) throws {
        var values: [String: Any] = [
            "id": exercise.id,
            "names": try JSONEncoder().encode(exercise.names),
            "muscleGroupRaw": exercise.primaryMuscle?.rawValue ?? exercise.muscleGroup.rawValue,
        ]
        values["masterKey"] = exercise.masterKey
        try LegacyStore.insert("ExerciseModel", values: values, schema: LiftraSchemaV2.self, at: url)
    }
}
