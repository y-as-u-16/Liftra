import AppIntents

struct LogCurrentExerciseSetIntent: AppIntent {
    static let title: LocalizedStringResource = "Log Set for Current Exercise"
    static let description = IntentDescription("Logs weight and reps for the exercise you logged last.")
    static let openAppWhenRun = false

    @Parameter(title: "Weight (kg)", requestValueDialog: "How many kilograms?")
    var weight: Double

    @Parameter(title: "Reps", requestValueDialog: "How many reps?")
    var reps: Int

    @Dependency private var dependencies: AppDependencies

    static var parameterSummary: some ParameterSummary {
        Summary("Log \(\.$weight) kg × \(\.$reps) reps")
    }

    func perform() async throws -> some IntentResult & ProvidesDialog {
        let set = try await runIntent {
            try await dependencies.logCurrentExerciseSet.execute(weightKg: weight, reps: reps, source: .siri)
        }
        return .result(dialog: IntentDialog(SetMessages.logged(set)))
    }
}
