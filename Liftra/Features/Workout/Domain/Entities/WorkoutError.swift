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
    /// 記録したセットは元の種目の記録なので、別の種目に入れ替えられない（Issue #80）。
    case exerciseHasLoggedSets
    case exerciseAlreadyAdded
}
