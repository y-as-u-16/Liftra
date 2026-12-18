enum MuscleGroup: String, Codable, CaseIterable, Sendable {
    case chest
    case back
    case shoulders
    case biceps
    case triceps
    case forearms
    case core
    case quadriceps
    case hamstrings
    case glutes
    case adductors
    case calves
    case fullBody
    case other
}

enum Equipment: String, Codable, CaseIterable, Sendable {
    case barbell
    case dumbbell
    case machine
    case cable
    case bodyweight
    case kettlebell
    case other
}

enum TrackingType: String, Codable, CaseIterable, Sendable {
    case weightAndReps
    case repsOnly
    case assistedWeightAndReps
    case duration
}

extension TrackingType {
    /// 利用者が切り替えられる記録方式（Issue #111）。アシストと時間は記録の形が違うので対象外。
    static let switchable: [TrackingType] = [.weightAndReps, .repsOnly]

    var isSwitchable: Bool {
        Self.switchable.contains(self)
    }

    var allowsBodyweight: Bool {
        self == .repsOnly
    }
}
