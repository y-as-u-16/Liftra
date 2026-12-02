enum WorkoutError: Error, Equatable, Sendable {
    case invalidWeight
    case invalidReps
    case exerciseNotFound
    case noPreviousSet
}
