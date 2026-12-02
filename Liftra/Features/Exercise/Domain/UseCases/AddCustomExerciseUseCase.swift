import Foundation

struct AddCustomExerciseUseCase: Sendable {
    static let maxNameLength = 40

    private let repository: any ExerciseRepository
    private let languageCode: String

    init(repository: any ExerciseRepository, languageCode: String) {
        self.repository = repository
        self.languageCode = languageCode
    }

    func execute(name rawName: String) async throws -> Exercise {
        let name = rawName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { throw ExerciseError.emptyName }
        guard name.count <= Self.maxNameLength else { throw ExerciseError.nameTooLong }

        let exercise = Exercise(
            id: UUID(),
            masterKey: nil,
            names: [languageCode: name],
            aliases: [],
            isCustom: true
        )
        // 同名があると Siri が候補を絞れず、毎回どちらかを聞き返すことになる。
        if let existing = try await repository.insertUnlessDuplicate(exercise) {
            throw ExerciseError.duplicate(existingName: existing.displayName(languageCode: languageCode))
        }
        return exercise
    }
}
