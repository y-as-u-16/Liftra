import Testing
@testable import Liftra

struct AddCustomExerciseUseCaseTests {
    @Test func 前後の空白を除いてカスタム種目を追加できる() async throws {
        let repository = InMemoryExerciseRepository(exercises: [.benchPress])
        let useCase = AddCustomExerciseUseCase(repository: repository, languageCode: "ja")

        let added = try await useCase.execute(name: "  ケーブルフライ ")

        #expect(added.displayName(languageCode: "ja") == "ケーブルフライ")
        #expect(added.isCustom)
        #expect(added.masterKey == nil)
        #expect(await repository.exercises.count == 2)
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
