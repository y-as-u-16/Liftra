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
        /// 約1年ぶんの履歴。カレンダー・分析・筋肉マップのいろいろな見え方の確認用。
        case history
    }

    static func provider(forLaunchScenario rawValue: String?) -> DependencyProvider? {
        guard let rawValue, let scenario = Scenario(rawValue: rawValue) else { return nil }
        do {
            let container = try LiftraModelContainer.make(inMemory: true)
            try seed(scenario, into: container, now: Date(), languageCode: AppLanguage.currentCode)
            return DependencyProvider(result: .success(AppDependencies(container: container, goals: InMemoryTrainingGoalRepository())))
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

        // 分割法は Push / Pull / Legs。直近が Push なので、ホームには「次は Pull」が出る。
        let routines = SplitTemplate.pushPullLegs.routines(using: catalog)
        for routine in routines {
            RoutineMapper.insert(routine, into: context)
        }
        let (push, pull, legs) = (routines[0], routines[1], routines[2])

        var workouts = [
            try finishedWorkout(push, daysAgo: 1, now: now, languageCode: languageCode, plan: [
                (exercise("barbell_bench_press"), normalSets([(75, 8), (75, 8), (75, 7)])),
                (exercise("incline_dumbbell_press"), normalSets([(26, 10), (26, 9), (26, 8)])),
                (exercise("overhead_press"), normalSets([(40, 8), (40, 8), (40, 7)])),
            ]),
            try finishedWorkout(legs, daysAgo: 3, now: now, languageCode: languageCode, plan: [
                (exercise("barbell_squat"), normalSets([(100, 5), (100, 5), (100, 5)])),
                (exercise("leg_press"), normalSets([(160, 10), (160, 10), (160, 9)])),
            ]),
            try finishedWorkout(pull, daysAgo: 5, now: now, languageCode: languageCode, plan: [
                (exercise("barbell_deadlift"), normalSets([(120, 5), (120, 5), (120, 5)])),
                (exercise("lat_pulldown"), normalSets([(60, 10), (60, 10), (60, 9)])),
                (exercise("bent_over_row"), normalSets([(60, 8), (60, 8), (60, 8)])),
                (exercise("dumbbell_curl"), normalSets([(12, 10), (12, 10), (12, 9)])),
            ]),
        ]

        if scenario == .history {
            let routines = SplitRoutines(push: push, pull: pull, legs: legs)
            workouts += try yearOfHistory(routines: routines, exercise: exercise, now: now, languageCode: languageCode)
        }

        if scenario == .activeWorkout {
            // Pull の日をルーティンから始め、最初の種目を2セットまで終えたところ。
            let started = now.addingTimeInterval(-24 * 60)
            let previous = Dictionary(uniqueKeysWithValues: workouts.flatMap { workout in
                workout.exercises.map(\.exerciseID).compactMap { id in
                    PreviousRecord(workout: workout, exerciseID: id).map { (id, $0) }
                }
            })
            var active = Workout.start(
                routine: pull,
                exercises: catalog,
                previousRecords: previous,
                languageCode: languageCode,
                at: started
            )
            for (minutes, set) in zip([6.0, 23.3], active.exercises[0].sets.prefix(2)) {
                active = try active.applying(
                    .completeSet(setID: set.id, weightKg: (set.weightKg ?? 0) + 2.5, reps: set.reps ?? 5, source: .manual),
                    at: started.addingTimeInterval(minutes * 60)
                )
            }
            workouts.append(active)
        }

        for workout in workouts {
            let model = WorkoutModel(id: workout.id)
            context.insert(model)
            WorkoutMapper.apply(workout, to: model, in: context, now: now)
        }
        try context.save()
    }

    struct DemoSet {
        let weightKg: Double
        let reps: Int
        var setType: SetType = .normal
    }

    typealias Plan = [(Exercise, [DemoSet])]

    static func normalSets(_ pairs: [(Double, Int)]) -> [DemoSet] {
        pairs.map { DemoSet(weightKg: $0.0, reps: $0.1) }
    }

    private static func finishedWorkout(
        _ routine: Routine,
        daysAgo: Int,
        now: Date,
        languageCode: String,
        plan: Plan
    ) throws -> Workout {
        try finishedWorkout(
            name: routine.name,
            routineID: routine.id,
            startedAt: now.addingTimeInterval(-Double(daysAgo) * 86_400),
            languageCode: languageCode,
            plan: plan
        )
    }

    static func finishedWorkout(
        name: String,
        routineID: UUID?,
        startedAt: Date,
        languageCode: String,
        plan: Plan
    ) throws -> Workout {
        var workout = Workout.start(name: name, at: startedAt, routineID: routineID)
        var clock = startedAt
        for (exercise, sets) in plan {
            clock = clock.addingTimeInterval(60)
            for set in sets {
                clock = clock.addingTimeInterval(3 * 60)
                (workout, _) = try workout.loggingSet(
                    SetInput(weightKg: set.weightKg, reps: set.reps, setType: set.setType, source: .manual),
                    for: exercise,
                    languageCode: languageCode,
                    at: clock
                )
            }
        }
        return try workout.finished(at: clock.addingTimeInterval(5 * 60))
    }
}
#endif
