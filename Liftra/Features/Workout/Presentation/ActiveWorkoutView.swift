import SwiftUI

// 次の区切りで実装する仮の画面。
struct ActiveWorkoutView: View {
    let viewModel: ActiveWorkoutViewModel
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Text("Workout")
                .toolbar {
                    Button("Close") { dismiss() }
                }
        }
    }
}

@MainActor
final class ActiveWorkoutViewModel {
    init(dependencies: AppDependencies, onExercisesChanged: @escaping @MainActor () -> Void) {}
}
