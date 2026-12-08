import Foundation
import Testing
@testable import Liftra

@MainActor
struct ExerciseLibraryViewModelTests {
    private func makeViewModel(onExercisesChanged: @escaping @MainActor () -> Void = {}) async throws -> ExerciseLibraryViewModel {
        let dependencies = AppDependencies(
            container: try LiftraModelContainer.make(inMemory: true),
            goals: InMemoryTrainingGoalRepository(),
            builtIns: StubBuiltInExerciseSource(exercises: [.benchPress, .squat]),
            languageCode: "ja"
        )
        let viewModel = ExerciseLibraryViewModel(
            dependencies: dependencies,
            languageCode: "ja",
            onExercisesChanged: onExercisesChanged
        )
        await viewModel.load()
        return viewModel
    }

    @Test func 種目を部位ごとに部位の順で並べる() async throws {
        let viewModel = try await makeViewModel()

        #expect(viewModel.sections.map(\.group) == [.chest, .quadriceps])
        #expect(viewModel.sections.first?.exercises == [.benchPress])
    }

    @Test func 検索すると一致した種目の部位だけが残る() async throws {
        let viewModel = try await makeViewModel()

        viewModel.searchText = Exercise.squat.displayName(languageCode: "ja")

        #expect(viewModel.sections.map(\.group) == [.quadriceps])
    }

    @Test func 部位を選んで自作種目を作ると一覧のその部位に入る() async throws {
        var changes = 0
        let viewModel = try await makeViewModel { changes += 1 }

        let error = await viewModel.create(name: "ケーブルフライ", targets: [MuscleTarget(muscle: .midChest, emphasis: .high)])

        #expect(error == nil)
        let chest = try #require(viewModel.sections.first { $0.group == .chest })
        #expect(chest.exercises.contains { $0.isCustom && viewModel.displayName(of: $0) == "ケーブルフライ" })
        #expect(changes == 1)
    }

    @Test func 標準の種目は非表示にして戻せる() async throws {
        var changes = 0
        let viewModel = try await makeViewModel { changes += 1 }
        let bench = try #require(viewModel.exercises.first { $0.masterKey == Exercise.benchPress.masterKey })

        await viewModel.archive(bench)

        #expect(!viewModel.exercises.contains { $0.id == bench.id })
        #expect(viewModel.hiddenBuiltIns.map(\.id) == [bench.id])

        await viewModel.restore(bench)

        #expect(viewModel.exercises.contains { $0.id == bench.id })
        #expect(viewModel.hiddenBuiltIns.isEmpty)
        #expect(changes == 2)
    }

    @Test func 非表示の標準種目と同じ名前で作るとその種目が戻り同名が並ばない() async throws {
        let viewModel = try await makeViewModel()
        let bench = try #require(viewModel.exercises.first { $0.masterKey == Exercise.benchPress.masterKey })
        await viewModel.archive(bench)

        let error = await viewModel.create(name: "ベンチプレス", targets: [MuscleTarget(muscle: .midChest, emphasis: .high)])

        #expect(error == nil)
        #expect(viewModel.exercises.filter { viewModel.displayName(of: $0) == "ベンチプレス" }.map(\.id) == [bench.id])
        #expect(viewModel.hiddenBuiltIns.isEmpty)
        #expect(viewModel.restoredNotice == RestoredExerciseNotice(name: "ベンチプレス", isCustom: false))
    }

    @Test func 新しく作ったときは戻したお知らせを出さない() async throws {
        let viewModel = try await makeViewModel()

        _ = await viewModel.create(name: "ケーブルフライ", targets: [MuscleTarget(muscle: .midChest, emphasis: .high)])

        #expect(viewModel.restoredNotice == nil)
    }

    @Test func 自作の種目を消すと一覧からも非表示の一覧からも消える() async throws {
        let viewModel = try await makeViewModel()
        _ = await viewModel.create(name: "ケーブルフライ", targets: [MuscleTarget(muscle: .midChest, emphasis: .high)])
        let custom = try #require(viewModel.exercises.first { $0.isCustom })

        await viewModel.archive(custom)

        #expect(!viewModel.exercises.contains { $0.id == custom.id })
        #expect(viewModel.hiddenBuiltIns.isEmpty)
    }

    @Test func 細かい部位を選んで作った種目はその筋肉で数える() async throws {
        let viewModel = try await makeViewModel()

        _ = await viewModel.create(name: "インクラインフライ", targets: [MuscleTarget(muscle: .upperChest, emphasis: .high)])

        let created = try #require(viewModel.exercises.first { $0.isCustom })
        #expect(created.primaryMuscle == .upperChest)
        #expect(created.muscleGroup == .chest)
    }

    @Test(arguments: [Exercise.benchPress.displayName(languageCode: "ja"), "", "  "])
    func 同じ名前や空の名前では作らず理由を返し変更も知らせない(name: String) async throws {
        var changes = 0
        let viewModel = try await makeViewModel { changes += 1 }

        let error = await viewModel.create(name: name, targets: [MuscleTarget(muscle: .midChest, emphasis: .high)])

        #expect(error != nil)
        #expect(viewModel.exercises.count == 2)
        #expect(changes == 0)
    }
}
