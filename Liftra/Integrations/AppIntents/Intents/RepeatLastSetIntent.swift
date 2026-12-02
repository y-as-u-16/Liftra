import AppIntents

struct RepeatLastSetIntent: AppIntent {
    static let title: LocalizedStringResource = "Repeat Last Set"
    static let description = IntentDescription("Logs the same exercise, weight and reps as your last set.")
    static let openAppWhenRun = false

    @Dependency private var provider: DependencyProvider

    func perform() async throws -> some IntentResult & ProvidesDialog {
        let logged = try await runIntent(provider) { dependencies in
            try await dependencies.repeatLastSet.execute(source: .siri)
        }
        return .result(dialog: IntentDialog(SetMessages.logged(logged)))
    }
}
