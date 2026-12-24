import Foundation

/// SNS に載せる1枚の画像の中身（Issue #131）。
/// メモと開始時刻は、本人が見せるつもりのない情報なので持たせない。
struct WorkoutShare: Equatable, Sendable {
    struct Entry: Identifiable, Equatable, Sendable {
        let id: UUID
        let name: String
        let setCount: Int
        /// 一番重い（補助なら一番軽い）セット。重さが同じなら回数の多い方。
        let topSet: WorkoutSet
        let weightMeaning: WeightMeaning
        /// topSet が自己ベストか。画像には topSet しか出ないため、ほかのセットの更新は含めない。
        let isPersonalRecord: Bool
    }

    let name: String
    let date: Date
    let duration: TimeInterval
    let setCount: Int
    let totalVolumeKg: Double
    let entries: [Entry]
    let muscles: [MuscleTarget]

    /// history には workout 自身や後のトレーニングが含まれていてもよい（それより前の記録とだけ比べる）。
    init(workout: Workout, history: [Workout], exercises: [Exercise]) {
        let known = Dictionary(exercises.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        let meaning = { (id: UUID) in known[id]?.weightMeaning ?? .lifted }
        let marks = PersonalRecords.marks(for: workout, history: history, weightMeaning: meaning)

        name = workout.name
        date = workout.startedAt
        duration = workout.duration(until: workout.finishedAt ?? workout.startedAt)
        setCount = workout.workingSetCount
        totalVolumeKg = workout.workingVolumeKg(weightMeaning: meaning)
        entries = workout.orderedExercises.compactMap { exercise in
            let meaning = meaning(exercise.exerciseID)
            guard let topSet = Self.topSet(of: exercise, meaning: meaning) else { return nil }
            return Entry(
                id: exercise.id,
                name: exercise.exerciseName,
                setCount: exercise.workingSetCount,
                topSet: topSet,
                weightMeaning: meaning,
                isPersonalRecord: marks[topSet.id] != nil
            )
        }
        muscles = Self.emphasized(TrainingSummary.setsByMuscle(workouts: [workout]) { known[$0]?.muscleWeights ?? [:] })
    }

    private static func topSet(of exercise: WorkoutExercise, meaning: WeightMeaning) -> WorkoutSet? {
        let load = { (set: WorkoutSet) in
            let weight = set.weightKg ?? 0
            return meaning == .assistance ? -weight : weight
        }
        return exercise.workingSets.max { (load($0), $0.reps ?? 0) < (load($1), $1.reps ?? 0) }
    }

    /// 週の目安で塗ると1日分ではほとんどの部位が薄くなるため、その日に一番やった部位を基準に3段階に分ける。
    private static func emphasized(_ sets: [Muscle: Double]) -> [MuscleTarget] {
        guard let most = sets.values.max(), most > 0 else { return [] }
        let targets = Muscle.allCases.compactMap { muscle -> MuscleTarget? in
            guard let count = sets[muscle], count > 0 else { return nil }
            let emphasis: MuscleEmphasis = switch count / most {
            case (2.0 / 3)...: .high
            case (1.0 / 3)...: .medium
            default: .low
            }
            return MuscleTarget(muscle: muscle, emphasis: emphasis)
        }
        return MuscleTarget.normalized(targets)
    }
}

extension Workout {
    /// 載せる種目があるか。ウォームアップだけの日は、画像に出すものが無い。
    var isShareable: Bool {
        status == .completed && exercises.contains { !$0.workingSets.isEmpty }
    }
}
