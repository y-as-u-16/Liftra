import AppIntents

struct LogCurrentExerciseSetIntent: AppIntent {
    static let title: LocalizedStringResource = "Log Set for Current Exercise"
    static let description = IntentDescription("Logs weight and reps for the exercise you logged last.")
    static let openAppWhenRun = false

    @Parameter(title: "Weight (kg)", requestValueDialog: "How many kilograms?")
    var weight: Double

    @Parameter(title: "Reps", requestValueDialog: "How many reps?")
    var reps: Int

    @Dependency private var provider: DependencyProvider

    static var parameterSummary: some ParameterSummary {
        Summary("Log \(\.$weight) kg × \(\.$reps) reps")
    }

    func perform() async throws -> some IntentResult & ProvidesDialog {
        let logged = try await runIntent(provider) { dependencies in
            try await dependencies.logCurrentExerciseSet.execute(
                input: SetInput(weightKg: weight, reps: reps, source: .siri)
            )
        }
        return .result(dialog: IntentDialog(SetMessages.logged(logged)))
    }
}
