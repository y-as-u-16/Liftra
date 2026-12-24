import Foundation

/// 終えたトレーニングのまとめ（Issue #80）。終えた直後に、何をどれだけやったかを一目で返す。
struct WorkoutSummary: Equatable, Sendable {
    let name: String
    let duration: TimeInterval
    let setCount: Int
    let exerciseCount: Int
    let totalVolumeKg: Double
    /// このトレーニングで自己ベストを更新した種目。種目の並び順。
    let records: [PersonalRecordEvent]

    /// history には workout 自身や後のトレーニングが含まれていてもよい（それより前の記録とだけ比べる）。
    init(workout: Workout, history: [Workout], weightMeaning: (UUID) -> WeightMeaning = { _ in .lifted }) {
        name = workout.name
        duration = workout.duration(until: workout.finishedAt ?? workout.startedAt)
        setCount = workout.workingSetCount
        exerciseCount = workout.exercises.filter { !$0.completedSets.isEmpty }.count
        totalVolumeKg = workout.workingVolumeKg(weightMeaning: weightMeaning)
        let earlier = history.filter { $0.id != workout.id && $0.startedAt < workout.startedAt }
        let order = Dictionary(
            workout.exercises.map { ($0.exerciseID, $0.sortOrder) },
            uniquingKeysWith: { first, _ in first }
        )
        records = PersonalRecords.events(in: earlier + [workout], weightMeaning: weightMeaning)
            .filter { $0.workoutID == workout.id }
            .sorted { (order[$0.exerciseID] ?? 0) < (order[$1.exerciseID] ?? 0) }
    }
}
