import Observation
import SwiftUI

@MainActor
@Observable
final class HistoryViewModel {
    static let limit = 50

    private(set) var workouts: [Workout] = []
    var errorMessage: LocalizedStringResource?

    private let dependencies: AppDependencies

    init(dependencies: AppDependencies) {
        self.dependencies = dependencies
    }

    func load() async {
        do {
            workouts = try await dependencies.getRecentWorkouts.execute(limit: Self.limit)
        } catch {
            errorMessage = ErrorMessages.message(for: error)
        }
    }
}

/// Phase 1 は完了したトレーニングの一覧だけ。カレンダーと詳細は Phase 4（設計書 3.4）。
struct HistoryView: View {
    @Bindable var viewModel: HistoryViewModel

    var body: some View {
        NavigationStack {
            Group {
                if viewModel.workouts.isEmpty {
                    ContentUnavailableView(
                        "No Workouts Yet",
                        systemImage: "calendar",
                        description: Text("Your finished workouts will appear here.")
                    )
                } else {
                    List(viewModel.workouts) { workout in
                        WorkoutSummaryRow(workout: workout)
                    }
                    .scrollContentBackground(.hidden)
                }
            }
            .background(Color.liftraBackground)
            .navigationTitle("History")
            .errorAlert($viewModel.errorMessage)
        }
        .task { await viewModel.load() }
    }
}
