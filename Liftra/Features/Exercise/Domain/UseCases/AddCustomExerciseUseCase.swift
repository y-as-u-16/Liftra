import Foundation

struct AddCustomExerciseUseCase: Sendable {
    static let maxNameLength = 40

    private let repository: any ExerciseRepository
    private let languageCode: String

    init(repository: any ExerciseRepository, languageCode: String) {
        self.repository = repository
        self.languageCode = languageCode
    }

    /// 筋肉も部位も選ばずに作った種目は「その他」になり、筋肉マップには出ない。
    /// 筋肉を選ばず部位だけ選んだときは、その部位の代表の筋肉で数える。
    /// 記録方式を渡さなければ、新しい種目は重量×回数で作り、非表示から戻す種目は元の記録方式を残す（#111）。
    func execute(
        name rawName: String,
        muscleTargets: [MuscleTarget] = [],
        muscleGroup: MuscleGroup = .other,
        equipment: Equipment = .other,
        trackingType: TrackingType? = nil
    ) async throws -> AddedCustomExercise {
        let name = rawName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { throw ExerciseError.emptyName }
        guard name.count <= Self.maxNameLength else { throw ExerciseError.nameTooLong }

        let targets = muscleTargets.isEmpty
            ? muscleGroup.representativeMuscle.map { [MuscleTarget(muscle: $0, emphasis: .high)] } ?? []
            : muscleTargets
        let exercise = Exercise(
            id: UUID(),
            masterKey: nil,
            names: [languageCode: name],
            aliases: [],
            muscleGroup: muscleGroup,
            muscleTargets: targets,
            equipment: equipment,
            trackingType: trackingType ?? .weightAndReps,
            isCustom: true
        )
        // 同名があると Siri が候補を絞れず、毎回どちらかを聞き返すことになる。
        let outcome = try await repository.insertUnlessDuplicate(
            exercise, musclesWereChosen: !muscleTargets.isEmpty, trackingTypeWasChosen: trackingType != nil
        )
        switch outcome {
        case .inserted:
            return AddedCustomExercise(exercise: exercise, wasRestored: false)
        case .restored(let hidden):
            return AddedCustomExercise(exercise: hidden, wasRestored: true)
        case .duplicate(let existing):
            throw ExerciseError.duplicate(existingName: existing.displayName(languageCode: languageCode))
        }
    }
}

struct AddedCustomExercise: Equatable, Sendable {
    let exercise: Exercise
    /// 同名の種目が非表示で残っていたので、新しく作らずにそれを戻した（Issue #52）。
    let wasRestored: Bool
}
