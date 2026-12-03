import Foundation

/// 自己ベストの指標（設計書 8.3）。
enum PersonalRecordKind: String, CaseIterable, Hashable, Sendable {
    case maxWeight
    case estimatedOneRepMax
    case setVolume
    case repsAtWeight
}

/// 1種目の自己ベスト。
struct ExerciseRecords: Equatable, Sendable {
    var maxWeightKg: Double?
    var maxEstimatedOneRepMaxKg: Double?
    var maxSetVolumeKg: Double?
    var maxRepsByWeightKg: [Double: Int] = [:]

    /// セットを取り込み、更新した指標を返す。比べる記録がまだ無い指標は更新扱いにしない
    /// （初回のトレーニングが印だらけになるのを避ける）。
    /// 自重種目の重量は「足した重り」で体重を含まないため、同じ重さでの最多回数だけを見る。
    mutating func register(_ set: WorkoutSet, isBodyweight: Bool = false) -> Set<PersonalRecordKind> {
        var broken: Set<PersonalRecordKind> = []
        if !isBodyweight {
            if Self.raise(&maxWeightKg, to: set.weightKg) { broken.insert(.maxWeight) }
            if Self.raise(&maxEstimatedOneRepMaxKg, to: set.estimatedOneRepMaxKg) { broken.insert(.estimatedOneRepMax) }
            if Self.raise(&maxSetVolumeKg, to: set.volumeKg) { broken.insert(.setVolume) }
        }
        if let reps = set.reps {
            let weight = set.weightKg ?? 0
            var best = maxRepsByWeightKg[weight].map(Double.init)
            if Self.raise(&best, to: Double(reps)) { broken.insert(.repsAtWeight) }
            maxRepsByWeightKg[weight] = best.map(Int.init)
        }
        return broken
    }

    /// 最大値を更新し、既存の記録を上回ったときだけ true を返す。
    private static func raise(_ current: inout Double?, to value: Double?) -> Bool {
        guard let value else { return false }
        guard let existing = current else {
            current = value
            return false
        }
        guard value > existing else { return false }
        current = value
        return true
    }
}

/// あるトレーニングのある種目で、自己ベストを更新したこと。値はその中で最後に更新したセット。
struct PersonalRecordEvent: Equatable, Sendable {
    let workoutID: UUID
    let date: Date
    let exerciseID: UUID
    let exerciseName: String
    let kinds: Set<PersonalRecordKind>
    let weightKg: Double?
    let reps: Int?
}

enum PersonalRecords {
    /// 完了したトレーニングから、種目 ID ごとの自己ベストを作る。
    static func make(
        from workouts: [Workout],
        isBodyweight: (UUID) -> Bool = { _ in false }
    ) -> [UUID: ExerciseRecords] {
        var records: [UUID: ExerciseRecords] = [:]
        for workout in chronological(workouts) {
            for exercise in workout.exercises {
                let bodyweight = isBodyweight(exercise.exerciseID)
                for set in exercise.workingSets {
                    _ = records[exercise.exerciseID, default: ExerciseRecords()].register(set, isBodyweight: bodyweight)
                }
            }
        }
        return records
    }

    /// workout の各セットが、それより前の記録に対して更新した指標（セット ID → 指標）。
    /// history には workout 自身や後のトレーニングが含まれていてもよい。
    static func marks(
        for workout: Workout,
        history: [Workout],
        isBodyweight: (UUID) -> Bool = { _ in false }
    ) -> [UUID: Set<PersonalRecordKind>] {
        let earlier = history.filter { $0.id != workout.id && $0.startedAt < workout.startedAt }
        var records = make(from: earlier, isBodyweight: isBodyweight)
        var marks: [UUID: Set<PersonalRecordKind>] = [:]
        for exercise in workout.exercises {
            let bodyweight = isBodyweight(exercise.exerciseID)
            for set in exercise.workingSets {
                let broken = records[exercise.exerciseID, default: ExerciseRecords()].register(set, isBodyweight: bodyweight)
                if !broken.isEmpty { marks[set.id] = broken }
            }
        }
        return marks
    }

    /// 自己ベストの更新を新しい順に返す。トレーニングと種目の組ごとに1件。
    static func events(
        in workouts: [Workout],
        isBodyweight: (UUID) -> Bool = { _ in false }
    ) -> [PersonalRecordEvent] {
        var records: [UUID: ExerciseRecords] = [:]
        var events: [PersonalRecordEvent] = []
        for workout in chronological(workouts) {
            for exercise in workout.exercises {
                let bodyweight = isBodyweight(exercise.exerciseID)
                var kinds: Set<PersonalRecordKind> = []
                var lastBroken: WorkoutSet?
                for set in exercise.workingSets {
                    let broken = records[exercise.exerciseID, default: ExerciseRecords()].register(set, isBodyweight: bodyweight)
                    guard !broken.isEmpty else { continue }
                    kinds.formUnion(broken)
                    lastBroken = set
                }
                guard let lastBroken else { continue }
                events.append(PersonalRecordEvent(
                    workoutID: workout.id,
                    date: workout.startedAt,
                    exerciseID: exercise.exerciseID,
                    exerciseName: exercise.exerciseName,
                    kinds: kinds,
                    weightKg: lastBroken.weightKg,
                    reps: lastBroken.reps
                ))
            }
        }
        return events.reversed()
    }

    static func lastRecordDate(of exerciseID: UUID, in events: [PersonalRecordEvent]) -> Date? {
        events.filter { $0.exerciseID == exerciseID }.map(\.date).max()
    }

    private static func chronological(_ workouts: [Workout]) -> [Workout] {
        workouts.filter { $0.status == .completed }.sorted { $0.startedAt < $1.startedAt }
    }
}
