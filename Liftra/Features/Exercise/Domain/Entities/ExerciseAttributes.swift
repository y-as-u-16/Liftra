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
