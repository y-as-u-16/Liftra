import Foundation

/// よくある分割法のひな形。日の名前は利用者向けの文言なので Presentation に置く（ARCHITECTURE.md #3）。
struct SplitTemplate: Identifiable, Sendable {
    struct Day: Sendable {
        let name: LocalizedStringResource
        let muscles: [MuscleGroup]
        /// 種目マスタの masterKey と、予定のセット数・回数
        let exercises: [(key: String, sets: Int, reps: Int)]
    }

    let id: String
    let name: LocalizedStringResource
    let days: [Day]

    /// 種目マスタに無い種目は飛ばして、ルーティンの値にする。
    func routines(using catalog: [Exercise]) -> [Routine] {
        days.enumerated().map { index, day in
            Routine(
                id: UUID(),
                name: String(localized: day.name),
                targetMuscles: day.muscles,
                exercises: day.exercises.enumerated().compactMap { order, planned in
                    catalog.first { $0.masterKey == planned.key }.map { exercise in
                        RoutineExercise(
                            id: UUID(),
                            exerciseID: exercise.id,
                            setCount: planned.sets,
                            targetWeightKg: nil,
                            targetReps: planned.reps,
                            restSeconds: nil,
                            sortOrder: order
                        )
                    }
                },
                sortOrder: index
            )
        }
    }

    static let all: [SplitTemplate] = [upperLower, pushPullLegs, fourDay]

    static let upperLower = SplitTemplate(id: "upperLower", name: "Upper / Lower", days: [
        Day(name: "Upper Body", muscles: [.chest, .back, .shoulders, .biceps, .triceps], exercises: [
            ("barbell_bench_press", 3, 8), ("lat_pulldown", 3, 10), ("overhead_press", 3, 8), ("dumbbell_curl", 3, 10),
        ]),
        Day(name: "Lower Body", muscles: [.quadriceps, .hamstrings, .glutes, .calves], exercises: [
            ("barbell_squat", 3, 5), ("barbell_deadlift", 3, 5), ("leg_press", 3, 10),
        ]),
    ])

    static let pushPullLegs = SplitTemplate(id: "pushPullLegs", name: "Push / Pull / Legs", days: [
        Day(name: "Push", muscles: [.chest, .shoulders, .triceps], exercises: [
            ("barbell_bench_press", 3, 8), ("incline_dumbbell_press", 3, 10), ("overhead_press", 3, 8), ("side_raise", 3, 12),
        ]),
        Day(name: "Pull", muscles: [.back, .biceps], exercises: [
            ("barbell_deadlift", 3, 5), ("lat_pulldown", 3, 10), ("bent_over_row", 3, 8), ("dumbbell_curl", 3, 10),
        ]),
        Day(name: "Legs", muscles: [.quadriceps, .hamstrings, .glutes, .calves], exercises: [
            ("barbell_squat", 3, 5), ("leg_press", 3, 10),
        ]),
    ])

    static let fourDay = SplitTemplate(id: "fourDay", name: "4-Day Split", days: [
        Day(name: "Chest Day", muscles: [.chest], exercises: [
            ("barbell_bench_press", 4, 8), ("incline_dumbbell_press", 3, 10),
        ]),
        Day(name: "Back Day", muscles: [.back], exercises: [
            ("barbell_deadlift", 3, 5), ("lat_pulldown", 3, 10), ("bent_over_row", 3, 8),
        ]),
        Day(name: "Shoulders & Arms Day", muscles: [.shoulders, .biceps, .triceps], exercises: [
            ("overhead_press", 3, 8), ("side_raise", 3, 12), ("dumbbell_curl", 3, 10),
        ]),
        Day(name: "Leg Day", muscles: [.quadriceps, .hamstrings, .glutes, .calves], exercises: [
            ("barbell_squat", 4, 6), ("leg_press", 3, 10),
        ]),
    ])
}
