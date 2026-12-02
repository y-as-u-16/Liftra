#if DEBUG
import Foundation
import SwiftData

/// 画面確認・スクショ用のデモデータ。DEBUG ビルドで `-LiftraDemoScenario <名前>` を付けて起動すると、
/// メモリ上のストアにデモデータを入れて起動する。実データのストアには触れない。
enum DemoData {
    static let launchKey = "LiftraDemoScenario"

    enum Scenario: String {
        case home
        case activeWorkout
    }

    static func provider(forLaunchScenario rawValue: String?) -> DependencyProvider? {
        guard let rawValue, let scenario = Scenario(rawValue: rawValue) else { return nil }
        do {
            let container = try LiftraModelContainer.make(inMemory: true)
            try seed(scenario, into: container, now: Date(), languageCode: AppLanguage.currentCode)
            return DependencyProvider(result: .success(AppDependencies(container: container)))
        } catch {
            return DependencyProvider(result: .failure(StoreUnavailableError(underlying: error)))
        }
    }

    static func seed(_ scenario: Scenario, into container: ModelContainer, now: Date, languageCode: String) throws {
        let context = ModelContext(container)
        let catalog = try BundledExerciseCatalog().load()
        for exercise in catalog {
            context.insert(ExerciseModel(exercise: exercise, now: now))
        }
        let exercise = { (key: String) in catalog.first { $0.masterKey == key }! }
        let upper = String(localized: "Upper Body")
        let lower = String(localized: "Lower Body")

        var workouts = [
            try finishedWorkout(upper, daysAgo: 1, now: now, languageCode: languageCode, plan: [
                (exercise("barbell_bench_press"), [(75, 4), (75, 4), (75, 4)]),
                (exercise("incline_dumbbell_press"), [(26, 8), (26, 8), (26, 7)]),
                (exercise("lat_pulldown"), [(60, 10), (60, 10), (60, 9)]),
            ]),
            try finishedWorkout(lower, daysAgo: 3, now: now, languageCode: languageCode, plan: [
                (exercise("barbell_squat"), [(100, 5), (100, 5), (100, 5)]),
                (exercise("barbell_deadlift"), [(120, 5), (120, 5)]),
                (exercise("leg_press"), [(160, 10), (160, 10)]),
            ]),
            try finishedWorkout(upper, daysAgo: 6, now: now, languageCode: languageCode, plan: [
                (exercise("barbell_bench_press"), [(72.5, 5), (72.5, 5), (72.5, 4)]),
                (exercise("overhead_press"), [(40, 8), (40, 8), (40, 7)]),
            ]),
        ]

        if scenario == .activeWorkout {
            let started = now.addingTimeInterval(-24 * 60)
            workouts.append(try workout(upper, startedAt: started, languageCode: languageCode, plan: [
                (exercise("barbell_bench_press"), [(77.5, 4), (77.5, 4), (77.5, 3)]),
                (exercise("incline_dumbbell_press"), [(26, 8)]),
            ]))
        }

        for workout in workouts {
            let model = WorkoutModel(id: workout.id)
            context.insert(model)
            WorkoutMapper.apply(workout, to: model, in: context, now: now)
        }
        try context.save()
    }

    private typealias Plan = [(Exercise, [(Double, Int)])]

    private static func finishedWorkout(
        _ name: String,
        daysAgo: Int,
        now: Date,
        languageCode: String,
        plan: Plan
    ) throws -> Workout {
        let started = now.addingTimeInterval(-Double(daysAgo) * 86_400)
        let inProgress = try workout(name, startedAt: started, languageCode: languageCode, plan: plan)
        return try inProgress.finished(at: started.addingTimeInterval(52 * 60))
    }

    private static func workout(_ name: String, startedAt: Date, languageCode: String, plan: Plan) throws -> Workout {
        var workout = Workout.start(name: name, at: startedAt)
        var clock = startedAt
        for (exercise, sets) in plan {
            for (weight, reps) in sets {
                clock = clock.addingTimeInterval(3 * 60)
                (workout, _) = try workout.loggingSet(
                    SetInput(weightKg: weight, reps: reps, source: .manual),
                    for: exercise,
                    languageCode: languageCode,
                    at: clock
                )
            }
        }
        return workout
    }
}
#endif
