import Foundation

enum WorkoutFormat {
    static func durationText(_ seconds: TimeInterval) -> String {
        Duration.seconds(seconds).formatted(.units(allowed: [.hours, .minutes], width: .abbreviated))
    }

    static func summary(_ workout: Workout, now: Date = Date()) -> LocalizedStringResource {
        "\(workout.completedSetCount) sets · \(durationText(workout.duration(until: now)))"
    }

    static func shortDate(_ date: Date) -> String {
        date.formatted(.dateTime.month(.abbreviated).day())
    }
}
