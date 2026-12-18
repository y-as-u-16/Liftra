import Foundation

/// 休憩・状況まわりの文言（通知・Siri・Live Activity で共有する）。
enum RestMessages {
    static let notificationTitle: LocalizedStringResource = "Rest's over"

    static func next(_ next: NextSet?) -> LocalizedStringResource {
        guard let next else { return "Time for your next set." }
        guard let reps = next.set.reps else { return "Next: \(next.exerciseName)" }
        guard let weight = next.set.weightKg else { return "Next: \(next.exerciseName), \(reps) reps" }
        return "Next: \(next.exerciseName), \(SetMessages.weightText(weight)) kg × \(reps) reps"
    }

    /// 「セット 2 / 3」。予定のセットが残っていなければ「5セット完了」。
    static func progress(_ workout: Workout) -> LocalizedStringResource {
        guard let next = workout.nextSet, let number = next.number else {
            return done(workout)
        }
        return setNumber(number, of: next.plannedCount)
    }

    static func done(_ workout: Workout) -> LocalizedStringResource {
        "\(workout.completedSetCount) sets done"
    }

    static func setNumber(_ number: Int, of plannedCount: Int) -> LocalizedStringResource {
        "Set \(number) / \(plannedCount)"
    }

    static let warmup: LocalizedStringResource = "Warm-up"

    static func extended(_ rest: RestTimer, now: Date) -> LocalizedStringResource {
        "Rest extended. \(remainingText(rest.remaining(at: now))) left."
    }

    static let skipped: LocalizedStringResource = "Rest skipped. Go for your next set."

    static func started(_ rest: RestTimer, now: Date) -> LocalizedStringResource {
        "Rest started: \(remainingText(rest.remaining(at: now)))."
    }

    /// 「プル、24分経過、5セット完了。休憩は残り1分20秒。次は…」
    static func status(_ workout: Workout, now: Date) -> LocalizedStringResource {
        let elapsed = WorkoutFormat.durationText(workout.duration(until: now))
        if let rest = workout.rest, rest.isRunning(at: now) {
            return "\(workout.name): \(workout.completedSetCount) sets in \(elapsed). Rest: \(remainingText(rest.remaining(at: now))) left. \(String(localized: next(workout.nextSet)))"
        }
        return "\(workout.name): \(workout.completedSetCount) sets in \(elapsed). \(String(localized: next(workout.nextSet)))"
    }

    static func previous(_ record: PreviousRecord?, exerciseName: String) -> LocalizedStringResource {
        guard let record else { return "No record yet for \(exerciseName)." }
        let sets = record.sets.compactMap { set -> String? in
            guard let reps = set.reps else { return nil }
            guard let weight = set.weightKg else { return String(localized: "\(reps) reps") }
            return "\(SetMessages.weightText(weight)) × \(reps)"
        }
        return "Last time on \(exerciseName) (\(WorkoutFormat.shortDate(record.workoutDate))): \(sets.joined(separator: ", "))."
    }

    static func remainingText(_ seconds: TimeInterval) -> String {
        Duration.seconds(seconds.rounded(.up)).formatted(.units(allowed: [.minutes, .seconds], width: .wide))
    }
}
