import Foundation

/// 種目の記録方式を「重量×回数」と「回数のみ」の間で切り替える（Issue #111）。
struct SetExerciseTrackingTypeUseCase: Sendable {
    private let repository: any ExerciseRepository

    init(repository: any ExerciseRepository) {
        self.repository = repository
    }

    /// - Returns: 記録方式を変えたか。切り替えの対象でない種目や記録方式では変えない。
    @discardableResult
    func execute(_ trackingType: TrackingType, exerciseID: UUID) async throws -> Bool {
        guard trackingType.isSwitchable,
              let current = try await repository.find(id: exerciseID),
              current.trackingType.isSwitchable else { return false }
        return try await repository.setTrackingType(trackingType, id: exerciseID)
    }
}
