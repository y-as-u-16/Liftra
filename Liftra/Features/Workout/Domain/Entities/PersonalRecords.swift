import Foundation

/// 自己ベストの指標（設計書 8.3）。
enum PersonalRecordKind: String, CaseIterable, Hashable, Sendable {
    case maxWeight
    case estimatedOneRepMax
    case setVolume
    case repsAtWeight
    /// 補助つき種目の、一番軽い補助。
    case leastAssistance
}

/// 1種目の自己ベスト。
struct ExerciseRecords: Equatable, Sendable {
    var maxWeightKg: Double?
    var maxEstimatedOneRepMaxKg: Double?
    var maxSetVolumeKg: Double?
    var minAssistanceKg: Double?
    var maxRepsByWeightKg: [Double: Int] = [:]

    /// セットを取り込み、更新した指標を返す。比べる記録がまだ無い指標は更新扱いにしない
    /// （初回のトレーニングが印だらけになるのを避ける）。
    /// 自重種目の重量は「足した重り」で体重を含まないため、同じ重さでの最多回数だけを見る。
    mutating func register(_ set: WorkoutSet, weightMeaning: WeightMeaning = .lifted) -> Set<PersonalRecordKind> {
        var broken: Set<PersonalRecordKind> = []
        switch weightMeaning {
        case .lifted:
            if Self.raise(&maxWeightKg, to: set.weightKg) { broken.insert(.maxWeight) }
            if Self.raise(&maxEstimatedOneRepMaxKg, to: set.estimatedOneRepMaxKg) { broken.insert(.estimatedOneRepMax) }
            if Self.raise(&maxSetVolumeKg, to: set.volumeKg) { broken.insert(.setVolume) }
        case .addedToBodyweight:
            break
        case .assistance:
            if lowerAssistance(to: set.weightKg ?? 0) { broken.insert(.leastAssistance) }
        }
        if let reps = set.reps {
            let weight = set.weightKg ?? 0
            var best = maxRepsByWeightKg[weight].map(Double.init)
            if Self.raise(&best, to: Double(reps)) { broken.insert(.repsAtWeight) }
            maxRepsByWeightKg[weight] = best.map(Int.init)
        }
        return broken
    }

    private mutating func lowerAssistance(to value: Double) -> Bool {
        var best = minAssistanceKg.map { -$0 }
        let isBroken = Self.raise(&best, to: -value)
        minAssistanceKg = best.map { -$0 }
        return isBroken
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
        weightMeaning: (UUID) -> WeightMeaning = { _ in .lifted }
    ) -> [UUID: ExerciseRecords] {
        var records: [UUID: ExerciseRecords] = [:]
        for workout in chronological(workouts) {
            for exercise in workout.exercises {
                let meaning = weightMeaning(exercise.exerciseID)
                for set in exercise.workingSets {
                    _ = records[exercise.exerciseID, default: ExerciseRecords()].register(set, weightMeaning: meaning)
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
        weightMeaning: (UUID) -> WeightMeaning = { _ in .lifted }
    ) -> [UUID: Set<PersonalRecordKind>] {
        let earlier = history.filter { $0.id != workout.id && $0.startedAt < workout.startedAt }
        var records = make(from: earlier, weightMeaning: weightMeaning)
        var marks: [UUID: Set<PersonalRecordKind>] = [:]
        for exercise in workout.exercises {
            let meaning = weightMeaning(exercise.exerciseID)
            for set in exercise.workingSets {
                let broken = records[exercise.exerciseID, default: ExerciseRecords()].register(set, weightMeaning: meaning)
                if !broken.isEmpty { marks[set.id] = broken }
            }
        }
        return marks
    }

    /// 自己ベストの更新を新しい順に返す。トレーニングと種目の組ごとに1件。
    static func events(
        in workouts: [Workout],
        weightMeaning: (UUID) -> WeightMeaning = { _ in .lifted }
    ) -> [PersonalRecordEvent] {
        var records: [UUID: ExerciseRecords] = [:]
        var events: [PersonalRecordEvent] = []
        for workout in chronological(workouts) {
            for exercise in workout.exercises {
                let meaning = weightMeaning(exercise.exerciseID)
                var kinds: Set<PersonalRecordKind> = []
                var lastBroken: WorkoutSet?
                for set in exercise.workingSets {
                    let broken = records[exercise.exerciseID, default: ExerciseRecords()].register(set, weightMeaning: meaning)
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
