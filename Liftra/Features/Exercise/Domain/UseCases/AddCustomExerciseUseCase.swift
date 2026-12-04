import Foundation

struct AddCustomExerciseUseCase: Sendable {
    static let maxNameLength = 40

    private let repository: any ExerciseRepository
    private let languageCode: String

    init(repository: any ExerciseRepository, languageCode: String) {
        self.repository = repository
        self.languageCode = languageCode
    }

    /// 部位を選ばずに作った種目は「その他」になり、筋肉マップには出ない。
    /// 部位だけ選んだときは、その部位の代表の筋肉で数える。
    func execute(name rawName: String, muscleGroup: MuscleGroup = .other, primaryMuscle: Muscle? = nil) async throws -> Exercise {
        let name = rawName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { throw ExerciseError.emptyName }
        guard name.count <= Self.maxNameLength else { throw ExerciseError.nameTooLong }

        let exercise = Exercise(
            id: UUID(),
            masterKey: nil,
            names: [languageCode: name],
            aliases: [],
            muscleGroup: muscleGroup,
            primaryMuscle: primaryMuscle,
            isCustom: true
        )
        // 同名があると Siri が候補を絞れず、毎回どちらかを聞き返すことになる。
        switch try await repository.insertUnlessDuplicate(exercise) {
        case .inserted:
            return exercise
        case .restored(let hidden):
            return hidden
        case .duplicate(let existing):
            throw ExerciseError.duplicate(existingName: existing.displayName(languageCode: languageCode))
        }
    }
}
