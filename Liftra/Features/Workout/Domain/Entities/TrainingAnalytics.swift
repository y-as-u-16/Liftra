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
    /// グラフの点をタップしたときに、値の元になったセット（重量×回数）を見せる（Issue #79）。
    var bestEstimateSet: LoggedSetValue?
    var topWeightSet: LoggedSetValue?
    var topRepsSet: LoggedSetValue?
    /// 種目ページの「最近の記録」に出す、記録した順の集計対象セット。
    var sets: [LoggedSetValue] = []

    /// 回数の無いセットは割る数に入れない。
    var averageRepsPerSet: Double? {
        let reps = sets.compactMap(\.reps)
        guard !reps.isEmpty else { return nil }
        return Double(reps.reduce(0, +)) / Double(reps.count)
    }
}

enum ProgressMetric: String, CaseIterable, Identifiable, Sendable {
    case estimatedOneRepMax
    case maxWeight
    case maxReps

    var id: String { rawValue }

    func value(of point: ExerciseProgressPoint) -> Double? {
        switch self {
        case .estimatedOneRepMax: point.bestEstimatedOneRepMaxKg
        case .maxWeight: point.maxWeightKg
        case .maxReps: point.maxReps.map(Double.init)
        }
    }

    func sourceSet(of point: ExerciseProgressPoint) -> LoggedSetValue? {
        switch self {
        case .estimatedOneRepMax: point.bestEstimateSet
        case .maxWeight: point.topWeightSet
        case .maxReps: point.topRepsSet
        }
    }

    /// 重量の記録が無い種目（自重・回数だけ）は最大回数だけを見る。
    static func available(for points: [ExerciseProgressPoint]) -> [ProgressMetric] {
        points.contains { $0.maxWeightKg != nil } ? [.estimatedOneRepMax, .maxWeight] : [.maxReps]
    }
}

struct LoggedSetValue: Equatable, Sendable {
    let weightKg: Double?
    let reps: Int?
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
                    workingSetCount: exercises.reduce(0) { $0 + $1.workingSetCount },
                    bestEstimateSet: sets.filter { $0.estimatedOneRepMaxKg != nil }
                        .max { ($0.estimatedOneRepMaxKg ?? 0) < ($1.estimatedOneRepMaxKg ?? 0) }.map(\.value),
                    topWeightSet: sets.filter { ($0.weightKg ?? 0) > 0 }
                        .max { ($0.weightKg ?? 0, $0.reps ?? 0) < ($1.weightKg ?? 0, $1.reps ?? 0) }.map(\.value),
                    topRepsSet: sets.filter { $0.reps != nil }
                        .max { ($0.reps ?? 0, $0.weightKg ?? 0) < ($1.reps ?? 0, $1.weightKg ?? 0) }.map(\.value),
                    sets: sets.map(\.value)
                )
            }
    }

    /// 成長を見たい人が多い BIG3。補助種目（セット数は多くなりがち）より先に見せる。
    static let primaryLiftKeys: Set<String> = ["barbell_bench_press", "barbell_squat", "barbell_deadlift"]

    /// 集計対象のセット数が多い順。同数なら名前順にして並びを一意にする。
    static func mostTrained(in workouts: [Workout]) -> [TrainedExercise] {
        var counts: [UUID: Int] = [:]
        var names: [UUID: String] = [:]
        for workout in workouts.filter({ $0.status == .completed }).sorted(by: { $0.startedAt < $1.startedAt }) {
            for exercise in workout.exercises where exercise.workingSetCount > 0 {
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
    /// 部位ごとのセット数。少しだけ効く部位は効き具合の重みを掛けて数える（Issue #75）。
    let setsByMuscleGroup: [MuscleGroup: Double]

    /// groupWeights は種目 ID から部位ごとの重みを引く。引けない種目は「その他」に1セットと数える。
    static func make(workouts: [Workout], groupWeights: (UUID) -> [MuscleGroup: Double]?) -> TrainingSummary {
        let completed = workouts.filter { $0.status == .completed }
        return TrainingSummary(
            workoutCount: completed.count,
            workingSetCount: completed.reduce(0) { $0 + $1.workingSetCount },
            volumeKg: completed.reduce(0) { $0 + $1.workingVolumeKg },
            setsByMuscleGroup: weightedSets(in: completed) { groupWeights($0) ?? [.other: 1] }
        )
    }

    /// 筋肉ごとの本番セット数に効き具合の重みを掛けて足す。筋肉が分からない種目（全身・その他）は数えない。
    static func setsByMuscle(workouts: [Workout], weights: (UUID) -> [Muscle: Double]) -> [Muscle: Double] {
        weightedSets(in: workouts.filter { $0.status == .completed }, weights: weights)
    }

    private static func weightedSets<Key: Hashable>(in completed: [Workout], weights: (UUID) -> [Key: Double]) -> [Key: Double] {
        var sets: [Key: Double] = [:]
        for exercise in completed.flatMap(\.exercises) {
            let count = exercise.workingSetCount
            guard count > 0 else { continue }
            for (key, weight) in weights(exercise.exerciseID) {
                sets[key, default: 0] += Double(count) * weight
            }
        }
        return sets
    }
}

private extension WorkoutSet {
    var value: LoggedSetValue {
        LoggedSetValue(weightKg: weightKg, reps: reps)
    }
}
