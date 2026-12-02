import Foundation
@testable import Liftra

extension Exercise {
    static func fixture(
        id: UUID = UUID(),
        masterKey: String? = nil,
        ja: String? = nil,
        en: String? = nil,
        aliases: [String] = [],
        isCustom: Bool = false
    ) -> Exercise {
        var names: [String: String] = [:]
        names["ja"] = ja
        names["en"] = en
        return Exercise(id: id, masterKey: masterKey, names: names, aliases: aliases, isCustom: isCustom)
    }

    static let benchPress = Exercise.fixture(
        masterKey: "barbell_bench_press",
        ja: "ベンチプレス",
        en: "Barbell Bench Press",
        aliases: ["ベンチ", "Bench", "Bench Press"]
    )

    static let squat = Exercise.fixture(
        masterKey: "barbell_squat",
        ja: "スクワット",
        en: "Barbell Squat",
        aliases: ["Squat"]
    )
}

extension WorkoutSet {
    static func fixture(
        exercise: Exercise = .benchPress,
        weightKg: Double = 75,
        reps: Int = 4,
        source: RecordSource = .manual,
        completedAt: Date = Date(timeIntervalSince1970: 0)
    ) -> WorkoutSet {
        WorkoutSet(
            id: UUID(),
            exerciseID: exercise.id,
            exerciseName: exercise.displayName(languageCode: "ja"),
            weightKg: weightKg,
            reps: reps,
            source: source,
            completedAt: completedAt
        )
    }
}

enum FixedClock {
    static let date = Date(timeIntervalSince1970: 1_800_000_000)
    static let now: @Sendable () -> Date = { date }
}
