enum WorkoutError: Error, Equatable, Sendable {
    case invalidWeight
    case invalidReps
    case exerciseNotFound
    case setNotFound
    case workoutAlreadyInProgress
    case noActiveWorkout
    /// 遅れて届いた操作の対象が、もう変えられない（操作より前に終了した・破棄した）。
    case workoutEnded
    case noCurrentExercise
    case noSetToUndo
    case noPreviousSet
    case noRestTimer
    case workoutNotFound
    case invalidRestSeconds
    /// 記録したセットは元の種目の記録なので、別の種目に入れ替えられない（Issue #80）。
    case exerciseHasLoggedSets
    case exerciseAlreadyAdded
    /// ほかのトレーニングが実施中で、続きを始められない（Issue #124）。
    case anotherWorkoutInProgress
    /// いちばん新しい記録でないか、終了から時間が経ちすぎて、続きを始められない（Issue #124）。
    case workoutNotResumable
}
