import Foundation
import Testing
@testable import Liftra

@MainActor
struct SplitViewModelTests {
    private func makeViewModel() async throws -> SplitViewModel {
        let dependencies = AppDependencies(
            container: try LiftraModelContainer.make(inMemory: true),
            goals: InMemoryTrainingGoalRepository(),
            builtIns: StubBuiltInExerciseSource(exercises: [.benchPress, .squat]),
            languageCode: "ja"
        )
        _ = try await dependencies.saveRoutine.execute(.fixture(name: "上半身A"))
        _ = try await dependencies.saveRoutine.execute(.fixture(name: "下半身"))
        _ = try await dependencies.saveRoutine.execute(.fixture(name: "上半身B"))
        let viewModel = SplitViewModel(dependencies: dependencies, languageCode: "ja")
        await viewModel.load()
        return viewModel
    }

    @Test func 同じメニューを順番に何度も入れて並べ替えられる() async throws {
        let viewModel = try await makeViewModel()
        let lower = try #require(viewModel.routines.first { $0.name == "下半身" })

        await viewModel.addToRotation(lower)
        #expect(viewModel.split.rotation.map(\.name) == ["上半身A", "下半身", "上半身B", "下半身"])

        await viewModel.moveRotation(from: [3], to: 0)
        #expect(viewModel.split.rotation.map(\.name) == ["下半身", "上半身A", "下半身", "上半身B"])
        #expect(viewModel.errorMessage == nil)
    }

    @Test func 順番から外してもメニューは残り最後の1つは外せない() async throws {
        let viewModel = try await makeViewModel()

        await viewModel.removeFromRotation(at: [0, 1])
        #expect(viewModel.split.rotation.map(\.name) == ["上半身B"])
        #expect(viewModel.routines.count == 3)

        await viewModel.removeFromRotation(at: [0])
        #expect(viewModel.split.rotation.map(\.name) == ["上半身B"])
    }

    @Test func 並べ替えても枠のIDは引き継がれ行が作り直されない() async throws {
        let viewModel = try await makeViewModel()
        let before = viewModel.slots

        await viewModel.moveRotation(from: [0], to: 3)

        #expect(viewModel.slots.map(\.id) == [before[1].id, before[2].id, before[0].id])
        #expect(viewModel.slots.map(\.routine.name) == ["下半身", "上半身B", "上半身A"])
        #expect(viewModel.isSavingRotation == false)
    }

    @Test func ひな形にすると回す順番もひな形の並びに戻る() async throws {
        let viewModel = try await makeViewModel()
        let lower = try #require(viewModel.routines.first { $0.name == "下半身" })
        await viewModel.addToRotation(lower)

        await viewModel.apply(.pushPullLegs)

        #expect(viewModel.split.rotation.map(\.id) == viewModel.routines.map(\.id))
        #expect(viewModel.slots.count == viewModel.routines.count)
        #expect(viewModel.split.next == viewModel.routines.first)
    }

    @Test func メニューを消すと順番からも外れる() async throws {
        let viewModel = try await makeViewModel()
        let lower = try #require(viewModel.routines.first { $0.name == "下半身" })
        await viewModel.addToRotation(lower)

        await viewModel.delete(at: [1])

        #expect(viewModel.routines.map(\.name) == ["上半身A", "上半身B"])
        #expect(viewModel.split.rotation.map(\.name) == ["上半身A", "上半身B"])
    }
}
