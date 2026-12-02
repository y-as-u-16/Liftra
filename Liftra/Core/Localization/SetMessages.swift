import Foundation

enum SetMessages {
    static func logged(_ set: WorkoutSet) -> LocalizedStringResource {
        "Logged \(set.exerciseName): \(weightText(set.weightKg)) kg × \(set.reps) reps."
    }

    static func undone(_ set: WorkoutSet) -> LocalizedStringResource {
        "Removed \(set.exerciseName): \(weightText(set.weightKg)) kg × \(set.reps) reps."
    }

    static func summary(_ set: WorkoutSet) -> LocalizedStringResource {
        "\(weightText(set.weightKg)) kg × \(set.reps) reps"
    }

    static func weightText(_ weightKg: Double) -> String {
        weightKg.formatted(.number.precision(.fractionLength(0...2)).grouping(.never))
    }
}
