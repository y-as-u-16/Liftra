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
    /// 週に何回・どんな人向けか。初めての人が選ぶ手がかりにする（Issue #80）。
    let recommendation: LocalizedStringResource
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

    /// 初めての人ほど上から選ぶので、易しい順に並べる。
    static let all: [SplitTemplate] = [fullBody, upperLower, pushPullLegs, fourDay]

    static let fullBody = SplitTemplate(
        id: "fullBody",
        name: "Full Body",
        recommendation: "2–3 days a week. Best for beginners.",
        days: [
            Day(name: "Full Body A", muscles: [.quadriceps, .glutes, .chest, .back, .shoulders], exercises: [
                ("barbell_squat", 3, 8), ("barbell_bench_press", 3, 8), ("lat_pulldown", 3, 10), ("dumbbell_shoulder_press", 3, 10),
            ]),
            Day(name: "Full Body B", muscles: [.hamstrings, .glutes, .quadriceps, .chest, .back], exercises: [
                ("barbell_deadlift", 3, 5), ("leg_press", 3, 10), ("incline_dumbbell_press", 3, 10), ("seated_cable_row", 3, 10),
            ]),
        ]
    )

    static let upperLower = SplitTemplate(id: "upperLower", name: "Upper / Lower", recommendation: "2–4 days a week. For beginners and up.", days: [
        Day(name: "Upper Body", muscles: [.chest, .back, .shoulders, .biceps, .triceps], exercises: [
            ("barbell_bench_press", 3, 8), ("lat_pulldown", 3, 10), ("overhead_press", 3, 8), ("dumbbell_curl", 3, 10),
        ]),
        Day(name: "Lower Body", muscles: [.quadriceps, .hamstrings, .glutes, .calves], exercises: [
            ("barbell_squat", 3, 5), ("barbell_deadlift", 3, 5), ("leg_press", 3, 10),
        ]),
    ])

    static let pushPullLegs = SplitTemplate(id: "pushPullLegs", name: "Push / Pull / Legs", recommendation: "3–6 days a week. For intermediate lifters.", days: [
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

    static let fourDay = SplitTemplate(id: "fourDay", name: "4-Day Split", recommendation: "4 days a week. For experienced lifters.", days: [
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
