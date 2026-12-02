enum WorkoutError: Error, Equatable, Sendable {
    case invalidWeight
    case invalidReps
    case exerciseNotFound
    case workoutAlreadyInProgress
    case noActiveWorkout
    case noCurrentExercise
    case noSetToUndo
    case noPreviousSet
}
