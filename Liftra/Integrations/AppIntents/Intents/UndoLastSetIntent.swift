import AppIntents

struct UndoLastSetIntent: AppIntent {
    static let title: LocalizedStringResource = "Undo Last Set"
    static let description = IntentDescription("Removes the set you logged last.")
    static let openAppWhenRun = false

    @Dependency private var provider: DependencyProvider

    func perform() async throws -> some IntentResult & ProvidesDialog {
        let removed = try await runIntent(provider) { dependencies in
            try await dependencies.undoLastSet.execute()
        }
        return .result(dialog: IntentDialog(SetMessages.undone(removed)))
    }
}
