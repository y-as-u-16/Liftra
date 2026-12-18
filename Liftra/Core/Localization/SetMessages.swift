import Foundation

enum SetMessages {
    // 文言を入れ子にすると、内側だけ端末の言語で組み立てられて言語が混ざるため、1つのキーにまとめる。
    static func logged(_ logged: LoggedSet) -> LocalizedStringResource {
        "Logged \(logged.exerciseName): \(weightText(logged.set.weightKg ?? 0)) kg × \(logged.set.reps ?? 0) reps."
    }

    static func undone(_ logged: LoggedSet) -> LocalizedStringResource {
        "Removed \(logged.exerciseName): \(weightText(logged.set.weightKg ?? 0)) kg × \(logged.set.reps ?? 0) reps."
    }

    static func summary(_ set: WorkoutSet) -> LocalizedStringResource {
        summary(weightKg: set.weightKg ?? 0, reps: set.reps ?? 0)
    }

    static func summary(weightKg: Double, reps: Int) -> LocalizedStringResource {
        "\(weightText(weightKg)) kg × \(reps) reps"
    }

    /// 「前回 57.5kg × 10回」。表の行・下部バーと同じキーを使う。
    static func previous(weightKg: Double, reps: Int) -> LocalizedStringResource {
        "Last time: \(weightText(weightKg)) kg × \(reps) reps"
    }

    static func workoutStarted() -> LocalizedStringResource {
        "Started your workout."
    }

    static func workoutFinished(_ workout: Workout) -> LocalizedStringResource {
        if workout.status == .cancelled {
            return "Ended the workout. It had no sets, so it won't be saved to your history."
        }
        return "Finished your workout: \(workout.completedSetCount) sets."
    }

    static func weightText(_ weightKg: Double) -> String {
        weightKg.formatted(.number.precision(.fractionLength(0...2)).grouping(.never))
    }
}
