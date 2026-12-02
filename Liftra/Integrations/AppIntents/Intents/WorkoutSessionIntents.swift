import AppIntents

struct StartWorkoutIntent: AppIntent {
    static let title: LocalizedStringResource = "Start Workout"
    static let description = IntentDescription("Starts a new workout.")
    static let openAppWhenRun = false

    @Dependency private var provider: DependencyProvider

    func perform() async throws -> some IntentResult & ProvidesDialog {
        _ = try await runIntent(provider) { dependencies in
            try await dependencies.startWorkout.execute()
        }
        return .result(dialog: IntentDialog(SetMessages.workoutStarted()))
    }
}

struct FinishWorkoutIntent: AppIntent {
    static let title: LocalizedStringResource = "Finish Workout"
    static let description = IntentDescription("Finishes the workout in progress.")
    static let openAppWhenRun = false

    @Dependency private var provider: DependencyProvider

    func perform() async throws -> some IntentResult & ProvidesDialog {
        let finished = try await runIntent(provider) { dependencies in
            try await dependencies.finishWorkout.execute()
        }
        return .result(dialog: IntentDialog(SetMessages.workoutFinished(finished)))
    }
}
