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
        /// 約3か月ぶんの履歴。カレンダーと分析の確認用。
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
                (exercise("barbell_bench_press"), [(75, 8), (75, 8), (75, 7)]),
                (exercise("incline_dumbbell_press"), [(26, 10), (26, 9), (26, 8)]),
                (exercise("overhead_press"), [(40, 8), (40, 8), (40, 7)]),
            ]),
            try finishedWorkout(legs, daysAgo: 3, now: now, languageCode: languageCode, plan: [
                (exercise("barbell_squat"), [(100, 5), (100, 5), (100, 5)]),
                (exercise("leg_press"), [(160, 10), (160, 10), (160, 9)]),
            ]),
            try finishedWorkout(pull, daysAgo: 5, now: now, languageCode: languageCode, plan: [
                (exercise("barbell_deadlift"), [(120, 5), (120, 5), (120, 5)]),
                (exercise("lat_pulldown"), [(60, 10), (60, 10), (60, 9)]),
                (exercise("bent_over_row"), [(60, 8), (60, 8), (60, 8)]),
                (exercise("dumbbell_curl"), [(12, 10), (12, 10), (12, 9)]),
            ]),
        ]

        if scenario == .history {
            workouts += try olderHistory(push: push, pull: pull, legs: legs, exercise: exercise, now: now, languageCode: languageCode)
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

    private typealias Plan = [(Exercise, [(Double, Int)])]

    /// 8〜90日前の Push / Pull / Legs。重量は2週ごとに少しずつ上げ、途中に2週の空白を入れる。
    private static func olderHistory(
        push: Routine,
        pull: Routine,
        legs: Routine,
        exercise: (String) -> Exercise,
        now: Date,
        languageCode: String
    ) throws -> [Workout] {
        let restWeeks = 4...5
        var workouts: [Workout] = []
        for (index, daysAgo) in stride(from: 8, through: 90, by: 2).enumerated() {
            guard !restWeeks.contains(daysAgo / 7), daysAgo % 10 != 0 else { continue }
            let step = Double((90 - daysAgo) / 14) * 2.5
            let routine = [push, pull, legs][index % 3]
            let plan: Plan
            switch index % 3 {
            case 0:
                plan = [
                    (exercise("barbell_bench_press"), [(40, 10), (65 + step, 8), (65 + step, 8), (65 + step, 6)]),
                    (exercise("overhead_press"), [(32.5 + step / 2, 8), (32.5 + step / 2, 8)]),
                ]
            case 1:
                plan = [
                    (exercise("barbell_deadlift"), [(100 + step * 2, 5), (100 + step * 2, 5)]),
                    (exercise("lat_pulldown"), [(50 + step, 10), (50 + step, 10), (50 + step, 9)]),
                ]
            default:
                plan = [
                    (exercise("barbell_squat"), [(85 + step, 5), (85 + step, 5), (85 + step, 5)]),
                    (exercise("leg_press"), [(140 + step * 2, 10), (140 + step * 2, 10)]),
                ]
            }
            var workout = try finishedWorkout(routine, daysAgo: daysAgo, now: now, languageCode: languageCode, plan: plan)
            if index % 3 == 0, let bench = workout.exercises.first?.sets.first {
                workout.exercises[0].sets[0].setType = bench.setType == .normal ? .warmup : bench.setType
            }
            workouts.append(workout)
        }
        return workouts
    }

    private static func finishedWorkout(
        _ routine: Routine,
        daysAgo: Int,
        now: Date,
        languageCode: String,
        plan: Plan
    ) throws -> Workout {
        let started = now.addingTimeInterval(-Double(daysAgo) * 86_400)
        var workout = Workout.start(name: routine.name, at: started, routineID: routine.id)
        var clock = started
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
        return try workout.finished(at: started.addingTimeInterval(52 * 60))
    }
}
#endif
