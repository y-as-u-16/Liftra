import AppIntents
import SwiftUI

@main
struct LiftraApp: App {
    @State private var viewModel: WorkoutLogViewModel

    init() {
        let dependencies = AppDependencies.live()
        // Siri はアプリを画面なしで起動して Intent を実行する。そのときも init は通るので、ここで登録する。
        AppDependencyManager.shared.add(dependency: dependencies)
        _viewModel = State(
            initialValue: WorkoutLogViewModel(
                dependencies: dependencies,
                onExercisesChanged: { LiftraShortcuts.updateAppShortcutParameters() }
            )
        )
    }

    var body: some Scene {
        WindowGroup {
            WorkoutLogView(viewModel: viewModel)
        }
    }
}
