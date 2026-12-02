import Foundation

struct WorkoutSet: Identifiable, Equatable, Sendable {
    let id: UUID
    let exerciseID: UUID
    let exerciseName: String
    let weightKg: Double
    let reps: Int
    let source: RecordSource
    let completedAt: Date
}

enum RecordSource: String, Codable, Sendable {
    case manual
    case siri
    case shortcut
    case appleWatch
    case imported
}
