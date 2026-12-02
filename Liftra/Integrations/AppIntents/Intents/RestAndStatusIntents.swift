import AppIntents
import Foundation

struct ExtendRestTimerIntent: AppIntent {
    static let title: LocalizedStringResource = "Extend Rest"
    static let description = IntentDescription("Adds time to the rest timer.")
    static let openAppWhenRun = false

    @Parameter(title: "Seconds", default: 30, inclusiveRange: (5, 600))
    var seconds: Int

    @Dependency private var provider: DependencyProvider

    func perform() async throws -> some IntentResult & ProvidesDialog {
        let workout = try await runIntent(provider) { try await $0.restTimer.extend(by: seconds) }
        guard let rest = workout.rest else { throw IntentFailure(WorkoutError.noRestTimer) }
        return .result(dialog: IntentDialog(RestMessages.extended(rest, now: Date())))
    }
}

struct SkipRestTimerIntent: AppIntent {
    static let title: LocalizedStringResource = "Skip Rest"
    static let description = IntentDescription("Ends the rest timer now.")
    static let openAppWhenRun = false

    @Dependency private var provider: DependencyProvider

    func perform() async throws -> some IntentResult & ProvidesDialog {
        _ = try await runIntent(provider) { try await $0.restTimer.skip() }
        return .result(dialog: IntentDialog(RestMessages.skipped))
    }
}

struct StartRestTimerIntent: AppIntent {
    static let title: LocalizedStringResource = "Start Rest"
    static let description = IntentDescription("Starts the rest timer for the current exercise.")
    static let openAppWhenRun = false

    @Parameter(title: "Seconds", inclusiveRange: (5, 3600))
    var seconds: Int?

    @Dependency private var provider: DependencyProvider

    func perform() async throws -> some IntentResult & ProvidesDialog {
        let workout = try await runIntent(provider) { try await $0.restTimer.start(seconds: seconds) }
        guard let rest = workout.rest else { throw IntentFailure(WorkoutError.noRestTimer) }
        return .result(dialog: IntentDialog(RestMessages.started(rest, now: Date())))
    }
}

struct GetWorkoutStatusIntent: AppIntent {
    static let title: LocalizedStringResource = "Workout Status"
    // 記録の中身を読み上げるため、ロック中は解除を求める。
    static let authenticationPolicy: IntentAuthenticationPolicy = .requiresAuthentication
    static let description = IntentDescription("Tells you how your workout is going: sets done, rest left and your next set.")
    static let openAppWhenRun = false

    @Dependency private var provider: DependencyProvider

    func perform() async throws -> some IntentResult & ProvidesDialog {
        let workout = try await runIntent(provider) { dependencies in
            guard let active = try await dependencies.getActiveWorkout.execute() else {
                throw WorkoutError.noActiveWorkout
            }
            return active
        }
        return .result(dialog: IntentDialog(RestMessages.status(workout, now: Date())))
    }
}

struct GetPreviousRecordIntent: AppIntent {
    static let title: LocalizedStringResource = "Previous Record"
    static let authenticationPolicy: IntentAuthenticationPolicy = .requiresAuthentication
    static let description = IntentDescription("Tells you what you lifted last time for an exercise.")
    static let openAppWhenRun = false

    @Parameter(title: "Exercise", requestValueDialog: "Which exercise?")
    var exercise: ExerciseAppEntity

    @Dependency private var provider: DependencyProvider

    func perform() async throws -> some IntentResult & ProvidesDialog {
        let record = try await runIntent(provider) { try await $0.getPreviousRecord.execute(exerciseID: exercise.id) }
        return .result(dialog: IntentDialog(RestMessages.previous(record, exerciseName: exercise.name)))
    }
}

/// 記録の対象にする種目を切り替える。以後「Liftraでセットを記録」はこの種目に入る（設計書 4.2）。
struct SelectExerciseIntent: AppIntent {
    static let title: LocalizedStringResource = "Switch Exercise"
    static let authenticationPolicy: IntentAuthenticationPolicy = .requiresAuthentication
    static let description = IntentDescription("Makes an exercise the one you're logging.")
    static let openAppWhenRun = false

    @Parameter(title: "Exercise", requestValueDialog: "Which exercise?")
    var exercise: ExerciseAppEntity

    @Dependency private var provider: DependencyProvider

    func perform() async throws -> some IntentResult & ProvidesDialog {
        _ = try await runIntent(provider) { try await $0.addExerciseToWorkout.execute(exerciseID: exercise.id) }
        return .result(dialog: IntentDialog("Switched to \(exercise.name)."))
    }
}
