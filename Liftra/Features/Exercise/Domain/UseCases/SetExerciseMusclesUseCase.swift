import Foundation

/// 種目の部位と効き具合をあとから変える（Issue #74）。過去の記録の集計にも新しい部位が使われる。
struct SetExerciseMusclesUseCase: Sendable {
    private let repository: any ExerciseRepository

    init(repository: any ExerciseRepository) {
        self.repository = repository
    }

    /// - Returns: 部位を変えたか。
    @discardableResult
    func execute(_ targets: [MuscleTarget], exerciseID: UUID) async throws -> Bool {
        try await repository.setMuscleTargets(targets, id: exerciseID)
    }
}
