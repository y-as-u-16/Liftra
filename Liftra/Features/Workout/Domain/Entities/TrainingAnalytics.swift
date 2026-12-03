import Foundation

/// 種目の成長グラフの1点。1回のトレーニングにつき1点。
struct ExerciseProgressPoint: Equatable, Sendable {
    let workoutID: UUID
    let date: Date
    let maxWeightKg: Double?
    let bestEstimatedOneRepMaxKg: Double?
    let maxReps: Int?
    let volumeKg: Double
    let workingSetCount: Int
}

/// 分析画面で選べる種目。名前は記録時点のもの（後から種目名を変えても過去の表示は変えない）。
struct TrainedExercise: Equatable, Sendable {
    let exerciseID: UUID
    let exerciseName: String
    let workingSetCount: Int
}

enum ExerciseProgress {
    static func points(for exerciseID: UUID, in workouts: [Workout]) -> [ExerciseProgressPoint] {
        workouts
            .filter { $0.status == .completed }
            .sorted { $0.startedAt < $1.startedAt }
            .compactMap { workout in
                let exercises = workout.exercises.filter { $0.exerciseID == exerciseID }
                let sets = exercises.flatMap(\.workingSets)
                guard !sets.isEmpty else { return nil }
                return ExerciseProgressPoint(
                    workoutID: workout.id,
                    date: workout.startedAt,
                    maxWeightKg: sets.compactMap(\.weightKg).filter { $0 > 0 }.max(),
                    bestEstimatedOneRepMaxKg: sets.compactMap(\.estimatedOneRepMaxKg).max(),
                    maxReps: sets.compactMap(\.reps).max(),
                    volumeKg: sets.reduce(0) { $0 + ($1.volumeKg ?? 0) },
                    workingSetCount: exercises.reduce(0) { $0 + $1.workingSetCount }
                )
            }
    }

    /// 集計対象のセット数が多い順。同数なら名前順にして並びを一意にする。
    static func mostTrained(in workouts: [Workout]) -> [TrainedExercise] {
        var counts: [UUID: Int] = [:]
        var names: [UUID: String] = [:]
        for workout in workouts.filter({ $0.status == .completed }).sorted(by: { $0.startedAt < $1.startedAt }) {
            for exercise in workout.exercises where !exercise.workingSets.isEmpty {
                counts[exercise.exerciseID, default: 0] += exercise.workingSetCount
                names[exercise.exerciseID] = exercise.exerciseName
            }
        }
        return counts
            .map { TrainedExercise(exerciseID: $0.key, exerciseName: names[$0.key] ?? "", workingSetCount: $0.value) }
            .sorted {
                $0.workingSetCount != $1.workingSetCount
                    ? $0.workingSetCount > $1.workingSetCount
                    : $0.exerciseName < $1.exerciseName
            }
    }
}

/// 期間内のトレーニングのまとめ（設計書 3.5）。
struct TrainingSummary: Equatable, Sendable {
    let workoutCount: Int
    let workingSetCount: Int
    let volumeKg: Double
    let duration: TimeInterval
    /// 主働筋だけで数える。補助筋の加算は次回（docs/ui-spec-phase4.md 6章）。
    let setsByMuscleGroup: [MuscleGroup: Int]

    /// muscleGroup は種目 ID から部位を引く。引けない種目は「その他」に数える。
    static func make(workouts: [Workout], muscleGroup: (UUID) -> MuscleGroup?) -> TrainingSummary {
        let completed = workouts.filter { $0.status == .completed }
        var groups: [MuscleGroup: Int] = [:]
        for exercise in completed.flatMap(\.exercises) {
            let count = exercise.workingSetCount
            guard count > 0 else { continue }
            groups[muscleGroup(exercise.exerciseID) ?? .other, default: 0] += count
        }
        return TrainingSummary(
            workoutCount: completed.count,
            workingSetCount: completed.reduce(0) { $0 + $1.workingSetCount },
            volumeKg: completed.reduce(0) { $0 + $1.workingVolumeKg },
            duration: completed.reduce(0) { $0 + $1.duration(until: $1.finishedAt ?? $1.startedAt) },
            setsByMuscleGroup: groups
        )
    }
}
