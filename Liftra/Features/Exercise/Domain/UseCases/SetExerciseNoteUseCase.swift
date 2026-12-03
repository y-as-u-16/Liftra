import Foundation

/// 種目のメモを保存する。前後の空白は落とし、空なら消す。長すぎる分は切り詰める。
struct SetExerciseNoteUseCase: Sendable {
    private let repository: any ExerciseRepository

    init(repository: any ExerciseRepository) {
        self.repository = repository
    }

    /// - Returns: 保存後のメモ（消したら nil）。
    @discardableResult
    func execute(_ text: String, exerciseID: UUID) async throws -> String? {
        let note = Self.normalized(text)
        _ = try await repository.setNote(note, id: exerciseID)
        return note
    }

    static func normalized(_ text: String) -> String? {
        let trimmed = String(text.trimmingCharacters(in: .whitespacesAndNewlines).prefix(Exercise.maxNoteLength))
        return trimmed.isEmpty ? nil : trimmed
    }
}
