import Foundation

/// 種目を一覧から外す・戻す。記録と集計を残すため、自作の種目も消さずに外す。
struct ArchiveExerciseUseCase: Sendable {
    private let repository: any ExerciseRepository

    init(repository: any ExerciseRepository) {
        self.repository = repository
    }

    /// - Returns: 状態を変えたか。
    func archive(id: UUID) async throws -> Bool {
        try await repository.setArchived(true, id: id)
    }

    func restore(id: UUID) async throws -> Bool {
        try await repository.setArchived(false, id: id)
    }
}
