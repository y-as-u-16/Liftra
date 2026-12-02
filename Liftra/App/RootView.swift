import SwiftUI

struct RootView: View {
    let dependencies: AppDependencies
    let onExercisesChanged: @MainActor () -> Void

    @State private var homeViewModel: HomeViewModel
    @State private var historyViewModel: HistoryViewModel
    // 画面を開いている間は同じ ViewModel を使う。描画のたびに作り直すと入力途中の値が消える。
    @State private var workoutViewModel: ActiveWorkoutViewModel?
    @State private var hasCheckedActiveWorkout = false

    init(dependencies: AppDependencies, onExercisesChanged: @escaping @MainActor () -> Void) {
        self.dependencies = dependencies
        self.onExercisesChanged = onExercisesChanged
        _homeViewModel = State(initialValue: HomeViewModel(dependencies: dependencies))
        _historyViewModel = State(initialValue: HistoryViewModel(dependencies: dependencies))
    }

    var body: some View {
        TabView {
            Tab("Home", systemImage: "house") {
                HomeView(viewModel: homeViewModel) { openWorkout() }
            }
            Tab("History", systemImage: "calendar") {
                HistoryView(viewModel: historyViewModel)
            }
            Tab("Analytics", systemImage: "chart.line.uptrend.xyaxis") {
                ComingSoonView(title: "Analytics", systemImage: "chart.line.uptrend.xyaxis")
            }
            Tab("Settings", systemImage: "gearshape") {
                ComingSoonView(title: "Settings", systemImage: "gearshape")
            }
        }
        .fullScreenCover(
            isPresented: Binding(
                get: { workoutViewModel != nil },
                set: { if !$0 { workoutViewModel = nil } }
            ),
            onDismiss: refresh
        ) {
            if let workoutViewModel {
                ActiveWorkoutView(viewModel: workoutViewModel)
            }
        }
        // 設計書 3.3「アプリ強制終了後もトレーニングを復元可能」。起動時に実施中があれば開き直す。
        .task {
            guard !hasCheckedActiveWorkout else { return }
            hasCheckedActiveWorkout = true
            if (try? await dependencies.getActiveWorkout.execute()) != nil {
                openWorkout()
            }
        }
    }

    private func openWorkout() {
        workoutViewModel = ActiveWorkoutViewModel(dependencies: dependencies, onExercisesChanged: onExercisesChanged)
    }

    private func refresh() {
        Task {
            await homeViewModel.load()
            await historyViewModel.load()
        }
    }
}

private struct ComingSoonView: View {
    let title: LocalizedStringResource
    let systemImage: String

    var body: some View {
        NavigationStack {
            ContentUnavailableView {
                Label { Text(title) } icon: { Image(systemName: systemImage) }
            } description: {
                Text("Coming in a later phase.")
            }
            .background(Color.liftraBackground)
            .navigationTitle(Text(title))
        }
    }
}

struct StoreUnavailableView: View {
    var body: some View {
        ContentUnavailableView {
            Label("Can't Open Your Data", systemImage: "externaldrive.badge.exclamationmark")
        } description: {
            Text(ErrorMessages.storeUnavailable)
        }
    }
}
