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
}

@MainActor
struct ProgressionViewModelTests {
    @Test func 前回すべて目標に届いた種目は次の重量を提案し押すと残りのセットに入る() async throws {
        let dependencies = AppDependencies(
            container: try LiftraModelContainer.make(inMemory: true),
            goals: InMemoryTrainingGoalRepository(),
            builtIns: StubBuiltInExerciseSource(exercises: [.benchPress, .squat]),
            languageCode: "ja",
            defaultWorkoutName: "トレーニング",
            now: SteppingClock().now
        )
        for _ in 0..<2 {
            _ = try await dependencies.logSet.execute(exerciseID: Exercise.benchPress.id, input: .fixture(weightKg: 75, reps: 8))
        }
        _ = try await dependencies.finishWorkout.execute()
        let viewModel = ActiveWorkoutViewModel(dependencies: dependencies, languageCode: "ja")
        await viewModel.load()
        await viewModel.addExercise(.benchPress)
        await viewModel.addSet(to: try #require(viewModel.exercises.first))

        #expect(viewModel.suggestedWeightForNextSet == 77.5)

        await viewModel.applySuggestedWeight()

        #expect(viewModel.exercises.first?.sets.map(\.weightKg) == [77.5, 77.5])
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

    @Test func 無い種目にはメモを付けない() async throws {
        let repository = SwiftDataExerciseRepository(
            modelContainer: try LiftraModelContainer.make(inMemory: true),
            builtIns: StubBuiltInExerciseSource(exercises: [.benchPress])
        )

        #expect(try await !repository.setNote("x", id: UUID()))
    }

    @Test func V2で保存したストアをV3で開いても種目が残りメモを付けられる() async throws {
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
        let schema = Schema(versionedSchema: LiftraSchemaV2.self)
        let container = try ModelContainer(for: schema, configurations: [ModelConfiguration(schema: schema, url: url)])
        let context = ModelContext(container)
        context.insert(ExerciseModel(exercise: exercise, now: Date()))
        try context.save()
    }
}
