import SwiftUI

struct RootView: View {
    let dependencies: AppDependencies
    let onExercisesChanged: @MainActor () -> Void
    let requestsNotificationPermission: Bool

    @State private var homeViewModel: HomeViewModel
    @State private var historyViewModel: HistoryViewModel
    // 画面を開いている間は同じ ViewModel を使う。描画のたびに作り直すと入力途中の値が消える。
    @State private var workoutViewModel: ActiveWorkoutViewModel?
    @State private var hasCheckedActiveWorkout = false
    @Environment(\.scenePhase) private var scenePhase

    init(
        dependencies: AppDependencies,
        requestsNotificationPermission: Bool = true,
        onExercisesChanged: @escaping @MainActor () -> Void
    ) {
        self.dependencies = dependencies
        self.requestsNotificationPermission = requestsNotificationPermission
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
        // item で渡すと、閉じるアニメーションの間も中身が保たれ、一瞬空白が見えることがない。
        .fullScreenCover(item: $workoutViewModel, onDismiss: refresh) { viewModel in
            ActiveWorkoutView(viewModel: viewModel)
        }
        // 設計書 3.3「アプリ強制終了後もトレーニングを復元可能」。起動時に実施中があれば開き直す。
        .task {
            guard !hasCheckedActiveWorkout else { return }
            hasCheckedActiveWorkout = true
            let active = try? await dependencies.getActiveWorkout.execute()
            // 起動し直したときも、保存されている休憩に合わせて通知と Live Activity を出し直す。
            await RestTimerNotifications().sync(active)
            await RestLiveActivityController().sync(active)
            if active != nil {
                openWorkout()
            }
        }
        // Siri はアプリの外で記録・開始・終了するため、前面に戻るたびに読み直して反映する。
        .onChange(of: scenePhase) { _, phase in
            guard phase == .active else { return }
            refresh()
            if let workoutViewModel {
                Task { await workoutViewModel.load() }
            }
        }
    }

    private func openWorkout() {
        guard workoutViewModel == nil else { return }
        workoutViewModel = ActiveWorkoutViewModel(
            dependencies: dependencies,
            requestsNotificationPermission: requestsNotificationPermission,
            onExercisesChanged: onExercisesChanged
        )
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
