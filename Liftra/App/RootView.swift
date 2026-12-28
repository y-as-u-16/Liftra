import SwiftUI

struct RootView: View {
    let dependencies: AppDependencies
    let adsGate: AdsGate
    let adFreeStore: AdFreeStore
    let onExercisesChanged: @MainActor () -> Void

    @State private var homeViewModel: HomeViewModel
    @State private var historyViewModel: HistoryViewModel
    @State private var splitViewModel: SplitViewModel
    @State private var analyticsViewModel: AnalyticsViewModel
    // 画面を開いている間は同じ ViewModel を使う。描画のたびに作り直すと入力途中の値が消える。
    @State private var workoutViewModel: ActiveWorkoutViewModel?
    @State private var hasCheckedActiveWorkout = false
    @State private var selectedTab = RootTab.home
    @State private var analyticsReselectCount = 0
    @Environment(\.scenePhase) private var scenePhase

    init(
        dependencies: AppDependencies,
        adsGate: AdsGate,
        adFreeStore: AdFreeStore,
        onExercisesChanged: @escaping @MainActor () -> Void
    ) {
        self.dependencies = dependencies
        self.adsGate = adsGate
        self.adFreeStore = adFreeStore
        self.onExercisesChanged = onExercisesChanged
        _homeViewModel = State(initialValue: HomeViewModel(dependencies: dependencies))
        _historyViewModel = State(initialValue: HistoryViewModel(dependencies: dependencies))
        _splitViewModel = State(initialValue: SplitViewModel(dependencies: dependencies, onExercisesChanged: onExercisesChanged))
        _analyticsViewModel = State(initialValue: AnalyticsViewModel(dependencies: dependencies))
    }

    var body: some View {
        TabView(selection: tabSelection) {
            Tab("Home", systemImage: "house", value: RootTab.home) {
                HomeView(
                    viewModel: homeViewModel,
                    makeDetailViewModel: makeDetailViewModel,
                    onChanged: refresh,
                    onOpenMenu: { selectedTab = .menu }
                ) { openWorkout() }
                    .tint(Color.liftraInk)
            }
            Tab("Menu", systemImage: "list.bullet.rectangle", value: RootTab.menu) {
                SplitView(viewModel: splitViewModel)
                    .tint(Color.liftraInk)
            }
            Tab("History", systemImage: "calendar", value: RootTab.history) {
                HistoryView(
                    viewModel: historyViewModel,
                    makeDetailViewModel: makeDetailViewModel,
                    onChanged: refresh,
                    onOpenWorkout: openWorkout
                )
                    .tint(Color.liftraInk)
            }
            Tab("Analytics", systemImage: "chart.line.uptrend.xyaxis", value: RootTab.analytics) {
                AnalyticsView(
                    viewModel: analyticsViewModel,
                    makeDetailViewModel: makeDetailViewModel,
                    reselectCount: analyticsReselectCount,
                    onChanged: refresh,
                    onOpenWorkout: openWorkout
                )
                    .tint(Color.liftraInk)
            }
        }
        .modifier(ActiveWorkoutAccessory(
            workout: homeViewModel.activeWorkout,
            isEnabled: selectedTab != .home && workoutViewModel == nil,
            onOpen: openWorkout
        ))
        // 選択中のタブだけ朱にする。中身は黒（AccentColor）に戻し、朱が画面に広がらないようにする。
        .tint(Color.liftraVoiceText)
        // item で渡すと、閉じるアニメーションの間も中身が保たれ、一瞬空白が見えることがない。
        .fullScreenCover(item: $workoutViewModel, onDismiss: refresh) { viewModel in
            ActiveWorkoutView(viewModel: viewModel)
                .tint(Color.liftraInk)
        }
        // 設計書 3.3「アプリ強制終了後もトレーニングを復元可能」。起動時に実施中があれば開き直す。
        .task {
            guard !hasCheckedActiveWorkout else { return }
            hasCheckedActiveWorkout = true
            // アプリの更新で種目が増えたり1つにまとまったりしても、Siri の候補に出るようにする。
            onExercisesChanged()
            let active = try? await dependencies.getActiveWorkout.execute()
            if active != nil {
                openWorkout()
            }
            // 起動し直したときも、保存されている休憩に合わせて通知と Live Activity を出し直す。
            await dependencies.syncActiveWorkoutEffects(active)
            await dependencies.retryHealthExports.execute()
        }
        .task {
            Task { await adFreeStore.refresh() }
            await adFreeStore.observeUpdates()
        }
        .task(id: adsTrigger) {
            guard adsTrigger.isReady else { return }
            if adsGate.mayPrompt {
                // 起動画面や、記録画面が閉じるアニメーションに確認を重ねない。
                try? await Task.sleep(for: .seconds(1))
                guard !Task.isCancelled else { return }
            }
            // 確認の画面が出ると scenePhase が変わってこの task は取り消されるため、最後まで走る別の Task に渡す。
            Task { await adsGate.prepare(canInterrupt: { workoutViewModel == nil }) }
        }
        // Siri はアプリの外で記録・開始・終了するため、前面に戻るたびに読み直して反映する。
        .onChange(of: scenePhase) { _, phase in
            guard phase == .active else { return }
            refresh()
            // 期限切れは、問い合わせるまで StoreKit から知らせが来ないため、前面に戻るたびに確かめる。
            Task { await adFreeStore.refresh() }
            // ロック中に Siri で終えるとヘルスケアに書けずに残るので、開いたときに送り直す。
            Task { await dependencies.retryHealthExports.execute() }
            if let workoutViewModel {
                Task { await workoutViewModel.load() }
            }
        }
    }

    // 選択中のタブをもう一度押したことは selection の変化に現れないため、書き込みのたびに比べる（Issue #84）。
    private var tabSelection: Binding<RootTab> {
        Binding(
            get: { selectedTab },
            set: { tab in
                if tab == selectedTab, tab == .analytics { analyticsReselectCount += 1 }
                selectedTab = tab
            }
        )
    }

    private var adsTrigger: AdsPreparationTrigger {
        AdsPreparationTrigger(
            isActive: scenePhase == .active,
            hasFinishedWorkout: homeViewModel.lastWorkout != nil,
            isRecording: workoutViewModel != nil,
            allowsAds: adFreeStore.allowsAds
        )
    }

    private func openWorkout() {
        guard workoutViewModel == nil else { return }
        workoutViewModel = ActiveWorkoutViewModel(
            dependencies: dependencies,
            onExercisesChanged: onExercisesChanged
        )
    }

    private func makeDetailViewModel(_ id: UUID) -> WorkoutDetailViewModel {
        WorkoutDetailViewModel(id: id, dependencies: dependencies)
    }

    private func refresh() {
        Task {
            await homeViewModel.load()
            await splitViewModel.load()
            await historyViewModel.load()
            await analyticsViewModel.load()
        }
    }
}

private enum RootTab: Hashable {
    case home
    case menu
    case history
    case analytics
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
