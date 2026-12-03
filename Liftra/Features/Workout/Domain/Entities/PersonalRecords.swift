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
    mutating func register(_ set: WorkoutSet) -> Set<PersonalRecordKind> {
        var broken: Set<PersonalRecordKind> = []
        if Self.raise(&maxWeightKg, to: set.weightKg) { broken.insert(.maxWeight) }
        if Self.raise(&maxEstimatedOneRepMaxKg, to: set.estimatedOneRepMaxKg) { broken.insert(.estimatedOneRepMax) }
        if Self.raise(&maxSetVolumeKg, to: set.volumeKg) { broken.insert(.setVolume) }
        if let weight = set.weightKg, let reps = set.reps {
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

enum PersonalRecords {
    /// 完了したトレーニングから、種目 ID ごとの自己ベストを作る。
    static func make(from workouts: [Workout]) -> [UUID: ExerciseRecords] {
        var records: [UUID: ExerciseRecords] = [:]
        for workout in chronological(workouts.filter { $0.status == .completed }) {
            for exercise in workout.exercises {
                for set in exercise.workingSets {
                    _ = records[exercise.exerciseID, default: ExerciseRecords()].register(set)
                }
            }
        }
        return records
    }

    /// workout の各セットが、それより前の記録に対して更新した指標（セット ID → 指標）。
    /// history には workout 自身や後のトレーニングが含まれていてもよい。
    static func marks(for workout: Workout, history: [Workout]) -> [UUID: Set<PersonalRecordKind>] {
        let earlier = history.filter {
            $0.id != workout.id && $0.status == .completed && $0.startedAt < workout.startedAt
        }
        var records = make(from: earlier)
        var marks: [UUID: Set<PersonalRecordKind>] = [:]
        for exercise in workout.exercises {
            for set in exercise.workingSets {
                let broken = records[exercise.exerciseID, default: ExerciseRecords()].register(set)
                if !broken.isEmpty { marks[set.id] = broken }
            }
        }
        return marks
    }

    private static func chronological(_ workouts: [Workout]) -> [Workout] {
        workouts.sorted { $0.startedAt < $1.startedAt }
    }
}
