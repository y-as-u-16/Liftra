enum WorkoutError: Error, Equatable, Sendable {
    case invalidWeight
    case invalidReps
    case exerciseNotFound
    case setNotFound
    case workoutAlreadyInProgress
    case noActiveWorkout
    case noCurrentExercise
    case noSetToUndo
    case noPreviousSet
    case noRestTimer
    case workoutNotFound
    case invalidRestSeconds
}
