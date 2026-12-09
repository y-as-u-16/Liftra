import Foundation
import Testing
@testable import Liftra

/// 削除した自作種目と同じ名前で登録し直したとき（Issue #73）。
struct RestoreDeletedExerciseTests {
    private static let upperChest = [MuscleTarget(muscle: .upperChest, emphasis: .high)]

    private func makeDependencies(builtIns: [Exercise] = [.benchPress]) throws -> AppDependencies {
        AppDependencies(
            container: try LiftraModelContainer.make(inMemory: true),
            goals: InMemoryTrainingGoalRepository(muscleMapPeriod: .oneWeek),
            builtIns: StubBuiltInExerciseSource(exercises: builtIns),
            languageCode: "ja"
        )
    }

    /// 自作種目を作って1セット記録し、削除する。
    private func deletedCustomExercise(_ dependencies: AppDependencies) async throws -> Exercise {
        let created = try await dependencies.addCustomExercise.execute(
            name: "Cable Fly",
            muscleTargets: [MuscleTarget(muscle: .midChest, emphasis: .high)]
        ).exercise
        _ = try await dependencies.logSet.execute(exerciseID: created.id, input: .fixture())
        _ = try await dependencies.finishWorkout.execute()
        #expect(try await dependencies.archiveExercise.archive(id: created.id))
        return created
    }

    @Test func 削除した自作種目を別の部位で登録し直すと新しい部位と表記で戻り記録もつながる() async throws {
        let dependencies = try makeDependencies()
        let deleted = try await deletedCustomExercise(dependencies)

        let added = try await dependencies.addCustomExercise.execute(name: "cable fly", muscleTargets: Self.upperChest)

        #expect(added.wasRestored)
        #expect(added.exercise.id == deleted.id)
        #expect(added.exercise.muscleTargets == Self.upperChest)
        #expect(added.exercise.displayName(languageCode: "ja") == "cable fly")
        let listed = try #require(try await dependencies.getExercises.all().first { $0.id == deleted.id })
        #expect(listed.muscleTargets == Self.upperChest)
        #expect(listed.muscleGroup == .chest)
        let summary = try await dependencies.getMuscleMap.execute()
        #expect(summary.setsPerWeek[.upperChest] != nil)
        #expect(summary.setsPerWeek[.midChest] == nil)
    }

    @Test func 部位だけを選んで登録し直すと同じ部位なら元の細かい筋肉のまま戻る() async throws {
        let dependencies = try makeDependencies()
        let created = try await dependencies.addCustomExercise.execute(
            name: "Cable Fly",
            muscleTargets: [MuscleTarget(muscle: .lowerChest, emphasis: .high), MuscleTarget(muscle: .frontDelts, emphasis: .low)]
        ).exercise
        #expect(try await dependencies.archiveExercise.archive(id: created.id))

        let sameGroup = try await dependencies.addCustomExercise.execute(name: "Cable Fly", muscleGroup: .chest)

        #expect(sameGroup.wasRestored)
        #expect(sameGroup.exercise.muscleTargets == created.muscleTargets)
    }

    @Test func 部位を選ばずに登録し直すと元の部位のまま戻る() async throws {
        let dependencies = try makeDependencies()
        let deleted = try await deletedCustomExercise(dependencies)

        let added = try await dependencies.addCustomExercise.execute(name: "Cable Fly")

        #expect(added.wasRestored)
        #expect(added.exercise.muscleTargets == deleted.muscleTargets)
    }

    @Test func 非表示の標準種目と同じ名前なら標準種目の部位のまま戻す() async throws {
        let dependencies = try makeDependencies()
        let bench = try #require(try await dependencies.getExercises.all().first)
        _ = try await dependencies.archiveExercise.archive(id: bench.id)

        let added = try await dependencies.addCustomExercise.execute(name: "べんち", muscleTargets: Self.upperChest)

        #expect(added.wasRestored)
        #expect(added.exercise.id == bench.id)
        #expect(!added.exercise.isCustom)
        #expect(added.exercise.muscleTargets == bench.muscleTargets)
        #expect(added.exercise.displayName(languageCode: "ja") == "ベンチプレス")
    }

    @MainActor
    @Test func トレーニング中に登録し直しても戻したことを知らせる() async throws {
        let dependencies = try makeDependencies()
        _ = try await deletedCustomExercise(dependencies)
        let viewModel = ActiveWorkoutViewModel(dependencies: dependencies, languageCode: "ja", onExercisesChanged: {})
        await viewModel.load()
        let failure = await viewModel.createAndChoose(name: "Cable Fly", equipment: .cable, targets: [])

        #expect(failure == nil)

        #expect(viewModel.restoredNotice == RestoredExerciseNotice(name: "Cable Fly", isCustom: true))
        #expect(viewModel.exercises.first?.exerciseName == "Cable Fly")
    }

    @MainActor
    @Test func メニュー編集で登録し直しても戻したことを知らせ新しい部位にする() async throws {
        let dependencies = try makeDependencies()
        let deleted = try await deletedCustomExercise(dependencies)
        let split = SplitViewModel(dependencies: dependencies, languageCode: "ja")
        await split.load()
        let editor = split.makeEditor(for: nil)
        editor.toggle(.back)
        editor.searchText = "Cable Fly"

        let error = await editor.createFromSearchAndAdd()

        #expect(error == nil)
        #expect(editor.restoredNotice == RestoredExerciseNotice(name: "Cable Fly", isCustom: true))
        #expect(editor.draft.exercises.map(\.exerciseID) == [deleted.id])
        #expect(editor.catalog.first { $0.id == deleted.id }?.muscleGroup == .back)
    }

    @MainActor
    @Test func 種目一覧で登録し直すと新しい部位で一覧に出て戻したことを知らせる() async throws {
        let dependencies = try makeDependencies()
        let deleted = try await deletedCustomExercise(dependencies)
        let library = ExerciseLibraryViewModel(dependencies: dependencies, languageCode: "ja")
        await library.load()

        let error = await library.create(name: "Cable Fly", targets: Self.upperChest)

        #expect(error == nil)
        #expect(library.restoredNotice == RestoredExerciseNotice(name: "Cable Fly", isCustom: true))
        #expect(library.exercises.first { $0.id == deleted.id }?.primaryMuscle == .upperChest)
    }
}
