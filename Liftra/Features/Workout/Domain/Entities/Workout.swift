import Foundation

/// トレーニング1回分の集約。変更は Workout+Operations の関数で新しい値を作って行う。
struct Workout: Identifiable, Equatable, Sendable {
    static let defaultRestSeconds = 180

    let id: UUID
    var name: String
    let startedAt: Date
    var finishedAt: Date?
    var status: WorkoutStatus
    var activeExerciseID: UUID?
    var routineID: UUID?
    var note: String?
    var exercises: [WorkoutExercise]
    var rest: RestTimer? = nil
    /// 終了してから続きを始めるまでの空き時間（古い順）。トレーニング時間に数えない（Issue #124）。
    var breaks: [DateInterval] = []

    static func start(name: String, at date: Date, id: UUID = UUID(), routineID: UUID? = nil) -> Workout {
        Workout(
            id: id,
            name: name,
            startedAt: date,
            finishedAt: nil,
            status: .inProgress,
            activeExerciseID: nil,
            routineID: routineID,
            note: nil,
            exercises: []
        )
    }

    var isInProgress: Bool {
        status == .inProgress
    }

    var activeExercise: WorkoutExercise? {
        exercises.first { $0.id == activeExerciseID }
    }

    var completedSetCount: Int {
        exercises.reduce(0) { $0 + $1.completedSets.count }
    }

    /// 予定に入れたまま、まだ完了していないセット。終了すると保存されない。
    var remainingSetCount: Int {
        exercises.reduce(0) { $0 + $1.sets.count - $1.completedSets.count }
    }

    /// 最後に完了したセット。並び順ではなく完了日時で決める（種目を行き来して記録するため）。
    var lastCompletedSet: LoggedSet? {
        lastCompletedSet(asOf: .distantFuture)
    }

    func lastCompletedSet(asOf date: Date) -> LoggedSet? {
        var latest: LoggedSet?
        for exercise in orderedExercises {
            for set in exercise.completedSets {
                if let completedAt = set.completedAt, completedAt > date { continue }
                // 同時刻なら並び順が後のものを新しいとみなし、結果を一意に決める。
                if let current = latest?.set.completedAt, let candidate = set.completedAt, candidate < current {
                    continue
                }
                latest = LoggedSet(workout: self, exercise: exercise, set: set)
            }
        }
        return latest
    }

    func duration(until now: Date) -> TimeInterval {
        let elapsed = (finishedAt ?? now).timeIntervalSince(startedAt)
        return max(0, elapsed - breaks.reduce(0) { $0 + $1.duration })
    }
}

struct WorkoutExercise: Identifiable, Equatable, Sendable {
    let id: UUID
    let exerciseID: UUID
    /// 記録時点の種目名。後で種目名を変えても過去の記録の表示は変わらない（設計書 7.4）。
    let exerciseName: String
    var sortOrder: Int
    var restSeconds: Int
    var note: String?
    var sets: [WorkoutSet]

    /// 記録画面と同じセット順。完了日時の順だと、チェックを付け直したときに食い違う（#127）。
    var completedSets: [WorkoutSet] {
        sets.filter { $0.completedAt != nil }.sorted { $0.sortOrder < $1.sortOrder }
    }
}

struct WorkoutSet: Identifiable, Equatable, Sendable {
    let id: UUID
    var sortOrder: Int
    var weightKg: Double?
    var reps: Int?
    var durationSeconds: Int?
    var setType: SetType
    var completedAt: Date?
    var source: RecordSource
}

/// 記録・取り消しした1セットを、どの種目のものかと合わせて返すための値。
struct LoggedSet: Equatable, Sendable {
    let workoutID: UUID
    let workoutExerciseID: UUID
    let exerciseID: UUID
    let exerciseName: String
    let set: WorkoutSet

    init(workout: Workout, exercise: WorkoutExercise, set: WorkoutSet) {
        workoutID = workout.id
        workoutExerciseID = exercise.id
        exerciseID = exercise.exerciseID
        exerciseName = exercise.exerciseName
        self.set = set
    }
}

enum WorkoutStatus: String, Codable, Sendable {
    case inProgress
    case completed
    case cancelled
}

enum SetType: String, Codable, CaseIterable, Sendable {
    case warmup
    case normal
    case dropSet
    case failure
}

enum RecordSource: String, Codable, Sendable {
    case manual
    case siri
    case shortcut
    case appleWatch
    case imported
}
