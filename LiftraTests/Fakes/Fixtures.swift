import Foundation
import Synchronization
@testable import Liftra

extension Exercise {
    static func fixture(
        id: UUID = UUID(),
        masterKey: String? = nil,
        ja: String? = nil,
        en: String? = nil,
        aliases: [String] = [],
        muscleGroup: MuscleGroup = .other,
        equipment: Equipment = .other,
        trackingType: TrackingType = .weightAndReps,
        defaultRestSeconds: Int? = nil,
        isCustom: Bool = false
    ) -> Exercise {
        var names: [String: String] = [:]
        names["ja"] = ja
        names["en"] = en
        return Exercise(
            id: id,
            masterKey: masterKey,
            names: names,
            aliases: aliases,
            muscleGroup: muscleGroup,
            equipment: equipment,
            trackingType: trackingType,
            defaultRestSeconds: defaultRestSeconds,
            isCustom: isCustom
        )
    }

    static let benchPress = Exercise.fixture(
        masterKey: "barbell_bench_press",
        ja: "ベンチプレス",
        en: "Barbell Bench Press",
        aliases: ["ベンチ", "Bench", "Bench Press"],
        muscleGroup: .chest
    )

    static let squat = Exercise.fixture(
        masterKey: "barbell_squat",
        ja: "スクワット",
        en: "Barbell Squat",
        aliases: ["Squat"],
        muscleGroup: .quadriceps,
        defaultRestSeconds: 240
    )

    static let deadlift = Exercise.fixture(
        masterKey: "barbell_deadlift",
        ja: "デッドリフト",
        en: "Barbell Deadlift",
        muscleGroup: .back
    )

    static let pushUp = Exercise.fixture(
        masterKey: "push_up",
        ja: "腕立て伏せ",
        en: "Push-Up",
        muscleGroup: .chest,
        trackingType: .repsOnly
    )

    static let pullUp = Exercise.fixture(
        masterKey: "pull_up",
        ja: "懸垂",
        en: "Pull-Up",
        muscleGroup: .back
    )
}

extension SetInput {
    static func fixture(weightKg: Double = 75, reps: Int = 4, source: RecordSource = .manual) -> SetInput {
        SetInput(weightKg: weightKg, reps: reps, source: source)
    }
}

extension Workout {
    /// 指定した種目と (重量, 回数) の並びで記録したトレーニング。時刻は1分ずつ進める。
    static func fixture(
        startedAt: Date = Date(timeIntervalSince1970: 1_000_000),
        plan: [(Exercise, [(Double, Int)])] = [(.benchPress, [(75, 4)])],
        finished: Bool = false
    ) -> Workout {
        var workout = Workout.start(name: "Workout", at: startedAt)
        var clock = startedAt
        for (exercise, sets) in plan {
            for (weight, reps) in sets {
                clock = clock.addingTimeInterval(60)
                (workout, _) = try! workout.loggingSet(
                    SetInput(weightKg: weight, reps: reps, source: .manual),
                    for: exercise,
                    languageCode: "ja",
                    at: clock
                )
            }
        }
        return finished ? try! workout.finished(at: clock.addingTimeInterval(60)) : workout
    }
}

enum FixedClock {
    static let date = Date(timeIntervalSince1970: 1_800_000_000)
    static let now: @Sendable () -> Date = { date }
}

/// 呼ぶたびに1秒進む時計。同時刻のセットが並んで「最後のセット」が曖昧になるのを避ける。
final class SteppingClock: Sendable {
    private let current: Mutex<Date>

    init(start: Date = FixedClock.date) {
        current = Mutex(start)
    }

    var now: @Sendable () -> Date {
        { [self] in
            current.withLock { date in
                date = date.addingTimeInterval(1)
                return date
            }
        }
    }

    /// 日をまたいだトレーニングを作るために、時計を先へ飛ばす。
    func advance(by seconds: TimeInterval) {
        current.withLock { $0 = $0.addingTimeInterval(seconds) }
    }
}
