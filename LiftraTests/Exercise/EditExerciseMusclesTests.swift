import Foundation
import Testing
@testable import Liftra

struct EditExerciseMusclesTests {
    private static let upperHeavy = [
        MuscleTarget(muscle: .upperChest, emphasis: .high),
        MuscleTarget(muscle: .midChest, emphasis: .medium),
    ]

    @Test func 標準種目の部位を変えると再起動してもカタログで上書きされない() async throws {
        let container = try LiftraModelContainer.make(inMemory: true)
        let catalog = StubBuiltInExerciseSource(exercises: [.benchPress])
        let repository = SwiftDataExerciseRepository(modelContainer: container, builtIns: catalog)
        let bench = try #require(try await repository.all().first)

        #expect(try await repository.setMuscleTargets(Self.upperHeavy, id: bench.id))

        let relaunched = SwiftDataExerciseRepository(modelContainer: container, builtIns: catalog)
        #expect(try await relaunched.all().first?.muscleTargets == Self.upperHeavy)
    }

    @Test func 部位を変えていない標準種目だけが同梱データの部位の変更に合わせる() async throws {
        let container = try LiftraModelContainer.make(inMemory: true)
        let squat = Exercise.squat
        let firstCatalog = StubBuiltInExerciseSource(exercises: [.benchPress, squat])
        let repository = SwiftDataExerciseRepository(modelContainer: container, builtIns: firstCatalog)
        let bench = try #require(try await repository.all().first { $0.masterKey == Exercise.benchPress.masterKey })
        #expect(try await repository.setMuscleTargets(Self.upperHeavy, id: bench.id))

        let glutesFirst = [MuscleTarget(muscle: .glutes, emphasis: .high), MuscleTarget(muscle: .quadriceps, emphasis: .medium)]
        let updatedCatalog = StubBuiltInExerciseSource(exercises: [
            Exercise.benchPress.with(muscleTargets: [MuscleTarget(muscle: .lowerChest, emphasis: .high)]),
            squat.with(muscleTargets: glutesFirst),
        ])
        let relaunched = SwiftDataExerciseRepository(modelContainer: container, builtIns: updatedCatalog)
        let exercises = try await relaunched.all()

        #expect(exercises.first { $0.masterKey == squat.masterKey }?.muscleTargets == glutesFirst)
        #expect(exercises.first { $0.masterKey == Exercise.benchPress.masterKey }?.muscleTargets == Self.upperHeavy)
    }

    @Test func 部位を変えた標準種目は削除して登録し直しても変えた部位のまま() async throws {
        let container = try LiftraModelContainer.make(inMemory: true)
        let catalog = StubBuiltInExerciseSource(exercises: [.benchPress])
        let repository = SwiftDataExerciseRepository(modelContainer: container, builtIns: catalog)
        let bench = try #require(try await repository.all().first)
        #expect(try await repository.setMuscleTargets(Self.upperHeavy, id: bench.id))
        #expect(try await repository.setArchived(true, id: bench.id))

        let outcome = try await repository.insertUnlessDuplicate(
            Exercise.fixture(ja: "ベンチプレス", muscleGroup: .chest, isCustom: true)
        )

        guard case .restored(let restored) = outcome else {
            Issue.record("登録し直した種目が戻らなかった: \(outcome)")
            return
        }
        #expect(restored.muscleTargets == Self.upperHeavy)
        let relaunched = SwiftDataExerciseRepository(modelContainer: container, builtIns: catalog)
        #expect(try await relaunched.all().first?.muscleTargets == Self.upperHeavy)
    }

    @Test func 自作種目の部位を変えられ全部外すとその他になる() async throws {
        let repository = SwiftDataExerciseRepository(
            modelContainer: try LiftraModelContainer.make(inMemory: true),
            builtIns: StubBuiltInExerciseSource(exercises: [])
        )
        let custom = Exercise.fixture(ja: "ケーブルフライ", muscleGroup: .chest, isCustom: true)
        _ = try await repository.insertUnlessDuplicate(custom)

        #expect(try await repository.setMuscleTargets(Self.upperHeavy, id: custom.id))
        #expect(try await repository.find(id: custom.id)?.primaryMuscle == .upperChest)

        #expect(try await repository.setMuscleTargets([], id: custom.id))
        let cleared = try #require(try await repository.find(id: custom.id))
        #expect(cleared.muscleTargets.isEmpty)
        #expect(cleared.muscleGroup == .other)
    }

    @Test func 変わらないときや無い種目では変えなかったと返す() async throws {
        let repository = SwiftDataExerciseRepository(
            modelContainer: try LiftraModelContainer.make(inMemory: true),
            builtIns: StubBuiltInExerciseSource(exercises: [.benchPress])
        )
        let bench = try #require(try await repository.all().first)

        #expect(try await !repository.setMuscleTargets(bench.muscleTargets, id: bench.id))
        #expect(try await !repository.setMuscleTargets(Self.upperHeavy, id: UUID()))
    }

    @Test func 部位を変えると過去の記録もホームの集計に新しい部位で入る() async throws {
        let dependencies = AppDependencies(
            container: try LiftraModelContainer.make(inMemory: true),
            goals: InMemoryTrainingGoalRepository(muscleMapPeriod: .oneWeek),
            builtIns: StubBuiltInExerciseSource(exercises: [.benchPress]),
            languageCode: "ja"
        )
        let bench = try #require(try await dependencies.getExercises.all().first)
        _ = try await dependencies.logSet.execute(exerciseID: bench.id, input: .fixture())
        _ = try await dependencies.finishWorkout.execute()

        #expect(try await dependencies.setExerciseMuscles.execute(Self.upperHeavy, exerciseID: bench.id))
        let summary = try await dependencies.getMuscleMap.execute()

        let upper = try #require(summary.setsPerWeek[.upperChest])
        let middle = try #require(summary.setsPerWeek[.midChest])
        #expect(abs(middle / upper - MuscleEmphasis.medium.weight) < 1e-9)
    }

    @MainActor
    @Test func 一覧から部位を保存すると一覧に反映し変更を知らせる() async throws {
        let dependencies = AppDependencies(
            container: try LiftraModelContainer.make(inMemory: true),
            goals: InMemoryTrainingGoalRepository(),
            builtIns: StubBuiltInExerciseSource(exercises: [.benchPress]),
            languageCode: "ja"
        )
        var changes = 0
        let viewModel = ExerciseLibraryViewModel(dependencies: dependencies, languageCode: "ja") { changes += 1 }
        await viewModel.load()
        let bench = try #require(viewModel.exercises.first)

        let failure = await viewModel.saveMuscles(Self.upperHeavy, for: bench)

        #expect(failure == nil)
        #expect(viewModel.exercises.first?.muscleTargets == Self.upperHeavy)
        #expect(changes == 1)
    }
}
