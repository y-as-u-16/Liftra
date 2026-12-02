import AppIntents

struct UndoLastSetIntent: AppIntent {
    static let title: LocalizedStringResource = "Undo Last Set"
    static let description = IntentDescription("Removes the set you logged last.")
    static let openAppWhenRun = false

    @Dependency private var dependencies: AppDependencies

    func perform() async throws -> some IntentResult & ProvidesDialog {
        let set = try await runIntent {
            try await dependencies.undoLastSet.execute()
        }
        return .result(dialog: IntentDialog(SetMessages.undone(set)))
    }
}
