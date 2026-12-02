import AppIntents

struct LogSetIntent: AppIntent {
    static let title: LocalizedStringResource = "Log Set"
    static let description = IntentDescription("Logs a completed set with an exercise, weight and reps.")
    static let openAppWhenRun = false

    @Parameter(title: "Exercise", requestValueDialog: "Which exercise?")
    var exercise: ExerciseAppEntity

    @Parameter(title: "Weight (kg)", requestValueDialog: "How many kilograms?")
    var weight: Double

    @Parameter(title: "Reps", requestValueDialog: "How many reps?")
    var reps: Int

    @Dependency private var provider: DependencyProvider

    static var parameterSummary: some ParameterSummary {
        Summary("Log \(\.$exercise): \(\.$weight) kg × \(\.$reps) reps")
    }

    func perform() async throws -> some IntentResult & ProvidesDialog {
        let logged = try await runIntent(provider) { dependencies in
            try await dependencies.logSet.execute(
                exerciseID: exercise.id,
                input: SetInput(weightKg: weight, reps: reps, source: .siri)
            )
        }
        return .result(dialog: IntentDialog(SetMessages.logged(logged)))
    }
}
