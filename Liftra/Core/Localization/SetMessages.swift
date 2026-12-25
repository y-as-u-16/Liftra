import Foundation

enum SetMessages {
    // 文言を入れ子にすると、内側だけ端末の言語で組み立てられて言語が混ざるため、1つのキーにまとめる。
    // 重量が空のセットは自重なので「0 kg」と出さず回数だけにする（Issue #111）。
    static func logged(_ logged: LoggedSet) -> LocalizedStringResource {
        let reps = logged.set.reps ?? 0
        guard let weight = logged.set.weightKg else { return "Logged \(logged.exerciseName): \(reps) reps." }
        return "Logged \(logged.exerciseName): \(weightText(weight)) kg × \(reps) reps."
    }

    static func undone(_ logged: LoggedSet) -> LocalizedStringResource {
        let reps = logged.set.reps ?? 0
        guard let weight = logged.set.weightKg else { return "Removed \(logged.exerciseName): \(reps) reps." }
        return "Removed \(logged.exerciseName): \(weightText(weight)) kg × \(reps) reps."
    }

    static func summary(_ set: WorkoutSet) -> LocalizedStringResource {
        summary(weightKg: set.weightKg, reps: set.reps ?? 0)
    }

    static func summary(weightKg: Double?, reps: Int) -> LocalizedStringResource {
        guard let weightKg else { return "\(reps) reps" }
        return "\(weightText(weightKg)) kg × \(reps) reps"
    }

    /// これから記録する値。回数だけだと重量の入れ忘れに見えるため、自重と言い添える。
    static func planned(_ set: WorkoutSet) -> LocalizedStringResource {
        guard set.weightKg == nil else { return summary(set) }
        return "Bodyweight × \(set.reps ?? 0) reps"
    }

    /// 「前回 57.5kg × 10回」。表の行・下部バーと同じキーを使う。
    static func previous(weightKg: Double?, reps: Int) -> LocalizedStringResource {
        guard let weightKg else { return "Last time: \(reps) reps" }
        return "Last time: \(weightText(weightKg)) kg × \(reps) reps"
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
