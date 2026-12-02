import Foundation

/// 対象種目の、直近に完了したトレーニングでの記録（設計書 8.2）。入力欄の自動入力に使う。
struct PreviousRecord: Equatable, Sendable {
    let workoutDate: Date
    let sets: [WorkoutSet]

    init?(workout: Workout, exerciseID: UUID) {
        let sets = workout.exercises
            .filter { $0.exerciseID == exerciseID }
            .flatMap(\.completedSets)
            .sorted { $0.sortOrder < $1.sortOrder }
        guard !sets.isEmpty else { return nil }
        workoutDate = workout.startedAt
        self.sets = sets
    }

    /// n 番目（0 始まり）のセットの値。前回より多くセットを組んだら、前回の最後のセットを使う。
    func suggestedSet(at index: Int) -> WorkoutSet? {
        guard index >= 0, let last = sets.last else { return nil }
        return index < sets.count ? sets[index] : last
    }
}
