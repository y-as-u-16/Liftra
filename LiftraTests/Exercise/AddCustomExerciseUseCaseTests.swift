import Testing
@testable import Liftra

struct AddCustomExerciseUseCaseTests {
    @Test func 前後の空白を除いてカスタム種目を追加できる() async throws {
        let repository = InMemoryExerciseRepository(exercises: [.benchPress])
        let useCase = AddCustomExerciseUseCase(repository: repository, languageCode: "ja")

        let added = try await useCase.execute(name: "  ケーブルフライ ").exercise

        #expect(added.displayName(languageCode: "ja") == "ケーブルフライ")
        #expect(added.isCustom)
        #expect(added.masterKey == nil)
        #expect(await repository.exercises.count == 2)
    }

    @Test func 器具を選んで作れる_選ばなければその他になる() async throws {
        let repository = InMemoryExerciseRepository(exercises: [])
        let useCase = AddCustomExerciseUseCase(repository: repository, languageCode: "ja")

        let dumbbell = try await useCase.execute(name: "ダンベルフライ", equipment: .dumbbell).exercise
        let unspecified = try await useCase.execute(name: "謎の種目").exercise

        #expect(dumbbell.equipment == .dumbbell)
        #expect(unspecified.equipment == .other)
        #expect(await repository.exercises.first { $0.id == dumbbell.id }?.equipment == .dumbbell)
    }

    @Test func 非表示の同名の種目があれば新しく作らずにそれを戻して返す() async throws {
        let repository = InMemoryExerciseRepository(exercises: [.benchPress])
        _ = await repository.setArchived(true, id: Exercise.benchPress.id)
        let useCase = AddCustomExerciseUseCase(repository: repository, languageCode: "ja")

        let added = try await useCase.execute(name: "ベンチプレス")

        #expect(added.exercise.id == Exercise.benchPress.id)
        #expect(added.wasRestored)
        #expect(await repository.all().map(\.id) == [Exercise.benchPress.id])
    }

    @Test func 非表示の種目の別名で作っても新しく作らずに戻す() async throws {
        let repository = InMemoryExerciseRepository(exercises: [.benchPress])
        _ = await repository.setArchived(true, id: Exercise.benchPress.id)
        let useCase = AddCustomExerciseUseCase(repository: repository, languageCode: "ja")

        let added = try await useCase.execute(name: "Bench Press")

        #expect(added.exercise.id == Exercise.benchPress.id)
        #expect(await repository.exercises.count == 1)
    }

    @Test func 部位を選んで作ると筋肉マップに数えられる部位になる() async throws {
        let repository = InMemoryExerciseRepository()
        let useCase = AddCustomExerciseUseCase(repository: repository, languageCode: "ja")

        let chosen = try await useCase.execute(name: "ケーブルフライ", muscleGroup: .chest).exercise
        let unspecified = try await useCase.execute(name: "謎の種目").exercise

        #expect(chosen.muscleGroup == .chest)
        #expect(unspecified.muscleGroup == .other)
    }

    @Test(arguments: ["", "   "])
    func 空の名前は追加しない(name: String) async {
        let repository = InMemoryExerciseRepository()
        let useCase = AddCustomExerciseUseCase(repository: repository, languageCode: "ja")

        await #expect(throws: ExerciseError.emptyName) {
            try await useCase.execute(name: name)
        }
        #expect(await repository.exercises.isEmpty)
    }

    @Test func 長すぎる名前は追加しない() async {
        let useCase = AddCustomExerciseUseCase(repository: InMemoryExerciseRepository(), languageCode: "ja")
        let tooLong = String(repeating: "あ", count: AddCustomExerciseUseCase.maxNameLength + 1)

        await #expect(throws: ExerciseError.nameTooLong) {
            try await useCase.execute(name: tooLong)
        }
    }

    @Test func 既存の名前やエイリアスと同じ名前は追加しない() async {
        let repository = InMemoryExerciseRepository(exercises: [.benchPress])
        let useCase = AddCustomExerciseUseCase(repository: repository, languageCode: "ja")

        await #expect(throws: ExerciseError.duplicate(existingName: "ベンチプレス")) {
            try await useCase.execute(name: "べんち")
        }
        #expect(await repository.exercises.count == 1)
    }
}
