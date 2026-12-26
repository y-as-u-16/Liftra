import Foundation
import Testing
@testable import Liftra

/// 記録中に足した種目を、終えた後に元のルーティンへ入れる（Issue #146）。
struct RoutineAdditionsTests {
    private func workout(routineID: UUID?, _ plan: [(Exercise, Int)]) -> Workout {
        var workout = Workout.fixture(plan: plan.map { ($0.0, Array(repeating: (50, 8), count: $0.1)) }, finished: true)
        workout.routineID = routineID
        return workout
    }

    private func sut(
        routines: [Routine], exercises: [Exercise] = [.benchPress, .squat, .deadlift]
    ) -> (GetRoutineAdditionsUseCase, AddExerciseToRoutineUseCase, InMemoryRoutineRepository) {
        let repository = InMemoryRoutineRepository(routines: routines)
        let catalog = InMemoryExerciseRepository(exercises: exercises)
        return (
            GetRoutineAdditionsUseCase(routines: repository, exercises: catalog),
            AddExerciseToRoutineUseCase(routines: repository, exercises: catalog),
            repository
        )
    }

    @Test func ルーティンに無い種目だけを記録したセット数と一緒に挙げる() async throws {
        let chest = Routine.fixture(exercises: [(.benchPress, 3)])
        let (get, _, _) = sut(routines: [chest])

        let additions = try #require(try await get.execute(for: workout(routineID: chest.id, [(.benchPress, 3), (.squat, 4)])))

        #expect(additions.routineID == chest.id)
        #expect(additions.routineName == "胸の日")
        #expect(additions.items.map(\.exerciseID) == [Exercise.squat.id])
        #expect(additions.items.first?.setCount == 4)
        #expect(additions.items.first?.isAdded == false)
    }

    @Test func ルーティン無しと足した種目無しとルーティンが消えたときは何も挙げない() async throws {
        let chest = Routine.fixture(exercises: [(.benchPress, 3)])
        let (get, _, _) = sut(routines: [chest])

        #expect(try await get.execute(for: workout(routineID: nil, [(.squat, 1)])) == nil)
        #expect(try await get.execute(for: workout(routineID: chest.id, [(.benchPress, 1)])) == nil)
        #expect(try await get.execute(for: workout(routineID: UUID(), [(.squat, 1)])) == nil)
    }

    @Test func 非表示にした種目は次に始めるときに選べないので挙げない() async throws {
        let chest = Routine.fixture(exercises: [(.benchPress, 3)])
        let (get, _, _) = sut(routines: [chest], exercises: [.benchPress])

        #expect(try await get.execute(for: workout(routineID: chest.id, [(.squat, 1)])) == nil)
    }

    @Test func ウォームアップはセット数に数えず1から20に収める() async throws {
        let chest = Routine.fixture(exercises: [(.benchPress, 3)])
        let (get, _, _) = sut(routines: [chest])
        var warmupOnly = workout(routineID: chest.id, [(.squat, 2), (.deadlift, 25)])
        warmupOnly.exercises[0].sets = warmupOnly.exercises[0].sets.map { set in
            var warmup = set
            warmup.setType = .warmup
            return warmup
        }

        let additions = try #require(try await get.execute(for: warmupOnly))

        #expect(additions.items.map(\.setCount) == [1, 20])
    }

    @Test func 入れるとルーティンの最後に並び対象部位も加わる() async throws {
        let chest = Routine.fixture(exercises: [(.benchPress, 3)])
        let (_, add, repository) = sut(routines: [chest])

        try await add.execute(exerciseID: Exercise.squat.id, setCount: 4, to: chest.id)

        let saved = try #require(await repository.find(id: chest.id))
        #expect(saved.exercises.map(\.exerciseID) == [Exercise.benchPress.id, Exercise.squat.id])
        #expect(saved.exercises.map(\.sortOrder) == [0, 1])
        #expect(saved.exercises.last?.setCount == 4)
        #expect(saved.exercises.first == chest.exercises.first)
        #expect(saved.targetMuscles == [.chest, .quadriceps])
    }

    @Test func 同じ種目を同時に何度入れても1つしか並ばない() async throws {
        let chest = Routine.fixture(exercises: [(.benchPress, 3)])
        let dependencies = AppDependencies(
            container: try LiftraModelContainer.make(inMemory: true),
            goals: InMemoryTrainingGoalRepository(),
            builtIns: StubBuiltInExerciseSource(exercises: [.benchPress, .squat]),
            languageCode: "ja"
        )
        _ = try await dependencies.saveRoutine.execute(chest)

        try await withThrowingTaskGroup(of: Void.self) { group in
            for _ in 0..<10 {
                group.addTask {
                    try await dependencies.addExerciseToRoutine.execute(exerciseID: Exercise.squat.id, setCount: 3, to: chest.id)
                }
            }
            try await group.waitForAll()
        }

        let saved = try #require(try await dependencies.getRoutines.execute().first)
        #expect(saved.exercises.map(\.exerciseID) == [Exercise.benchPress.id, Exercise.squat.id])
    }

    @Test func 違う種目を同時に入れてもどちらも残る() async throws {
        let chest = Routine.fixture(exercises: [(.benchPress, 3)])
        let others = (0..<8).map { Exercise.fixture(masterKey: "other_\($0)", ja: "種目\($0)") }
        let dependencies = AppDependencies(
            container: try LiftraModelContainer.make(inMemory: true),
            goals: InMemoryTrainingGoalRepository(),
            builtIns: StubBuiltInExerciseSource(exercises: [.benchPress] + others),
            languageCode: "ja"
        )
        _ = try await dependencies.saveRoutine.execute(chest)

        try await withThrowingTaskGroup(of: Void.self) { group in
            for exercise in others {
                group.addTask {
                    try await dependencies.addExerciseToRoutine.execute(exerciseID: exercise.id, setCount: 3, to: chest.id)
                }
            }
            try await group.waitForAll()
        }

        let saved = try #require(try await dependencies.getRoutines.execute().first)
        #expect(Set(saved.exercises.map(\.exerciseID)) == Set(([.benchPress] + others).map(\.id)))
    }

    @Test func 元のルーティンが消えていれば入れられないと知らせる() async throws {
        let (_, add, _) = sut(routines: [])

        await #expect(throws: RoutineError.routineNotFound) {
            try await add.execute(exerciseID: Exercise.squat.id, setCount: 3, to: UUID())
        }
    }
}

@MainActor
struct RoutineAdditionsViewModelTests {
    private let chest = Routine.fixture(exercises: [(.benchPress, 3)])

    private func makeDependencies() async throws -> AppDependencies {
        let dependencies = AppDependencies(
            container: try LiftraModelContainer.make(inMemory: true),
            goals: InMemoryTrainingGoalRepository(),
            builtIns: StubBuiltInExerciseSource(exercises: [.benchPress, .squat, .deadlift]),
            languageCode: "ja",
            now: SteppingClock().now
        )
        _ = try await dependencies.saveRoutine.execute(chest)
        return dependencies
    }

    /// ルーティンから始め、ベンチプレスとスクワットを1セットずつ記録して終える。
    private func finishedWithSquat(_ dependencies: AppDependencies) async throws -> ActiveWorkoutViewModel {
        _ = try await dependencies.startWorkoutFromRoutine.execute(routineID: chest.id)
        for exercise in [Exercise.benchPress, .squat] {
            _ = try await dependencies.logSet.execute(exerciseID: exercise.id, input: .fixture())
        }
        let viewModel = ActiveWorkoutViewModel(dependencies: dependencies, languageCode: "ja")
        await viewModel.load()
        await viewModel.finish()
        return viewModel
    }

    @Test func 押したときだけルーティンに入り次に始めると並ぶ() async throws {
        let dependencies = try await makeDependencies()
        let viewModel = try await finishedWithSquat(dependencies)
        let item = try #require(viewModel.routineAdditions?.items.first)
        #expect(try await dependencies.getRoutines.execute().first?.exercises.count == 1)

        await viewModel.addToRoutine(item)

        #expect(viewModel.routineAdditions?.items.map(\.isAdded) == [true])
        #expect(viewModel.errorMessage == nil)
        viewModel.closeSummary()
        let next = try await dependencies.startWorkoutFromRoutine.execute(routineID: chest.id)
        #expect(next.orderedExercises.map(\.exerciseID) == [Exercise.benchPress.id, Exercise.squat.id])
    }

    @Test func 二度押しや続きを記録したあとでも重複しない() async throws {
        let dependencies = try await makeDependencies()
        let viewModel = try await finishedWithSquat(dependencies)
        let item = try #require(viewModel.routineAdditions?.items.first)

        async let first: Void = viewModel.addToRoutine(item)
        async let second: Void = viewModel.addToRoutine(item)
        _ = await (first, second)
        await viewModel.addToRoutine(item)
        await viewModel.resumeFinished()
        #expect(viewModel.routineAdditions == nil)
        await viewModel.finish()

        #expect(viewModel.summary != nil)
        #expect(viewModel.routineAdditions == nil)
        #expect(try await dependencies.getRoutines.execute().first?.exercises.count == 2)
    }

    @Test func 入れられなければ知らせて押す前の状態に戻る() async throws {
        let dependencies = try await makeDependencies()
        let viewModel = try await finishedWithSquat(dependencies)
        let item = try #require(viewModel.routineAdditions?.items.first)
        try await dependencies.deleteRoutine.execute(id: chest.id)

        await viewModel.addToRoutine(item)

        #expect(viewModel.errorMessage != nil)
        #expect(viewModel.routineAdditions?.items.map(\.isAdded) == [false])
        viewModel.errorMessage = nil
        _ = try await dependencies.saveRoutine.execute(chest)
        await viewModel.addToRoutine(item)
        #expect(viewModel.errorMessage == nil)
        #expect(viewModel.routineAdditions?.items.map(\.isAdded) == [true])
    }
}
