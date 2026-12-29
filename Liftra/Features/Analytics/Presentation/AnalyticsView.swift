import SwiftUI

enum AnalyticsRoute: Hashable {
    case exercise(UUID)
    case allExercises
    case workout(UUID)
}

/// 分析の概観（Issue #84）。結論 → 自己ベスト → 主要種目 → 週の回数 → 部位 → 合計 → 体組成の順。
struct AnalyticsView: View {
    @Bindable var viewModel: AnalyticsViewModel
    let makeDetailViewModel: (UUID) -> WorkoutDetailViewModel
    /// タブをもう一度押すたびに増える。奥の画面なら一番上の画面へ戻し、概観なら先頭までスクロールする。
    let reselectCount: Int
    let onChanged: () -> Void
    let onOpenWorkout: () -> Void

    @State private var path: [AnalyticsRoute] = []
    @State private var trendMuscle: Muscle?
    @State private var scrollPosition = ScrollPosition(edge: .top)
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        NavigationStack(path: $path) {
            ScrollView {
                VStack(alignment: .leading, spacing: Spacing.xl) {
                    content
                }
                .padding(.horizontal, Spacing.l)
                .padding(.bottom, Spacing.xl)
            }
            .scrollPosition($scrollPosition)
            .pinnedToTop(isShown: viewModel.hasAnyWorkouts, colorScheme: colorScheme) { periodBar }
            .onChange(of: reselectCount) {
                guard path.isEmpty else { return path.removeAll() }
                scrollPosition.scrollTo(edge: .top)
            }
            .background(Color.liftraBackground)
            .navigationTitle("Analytics")
            .navigationDestination(for: AnalyticsRoute.self, destination: destination)
            .sheet(item: $trendMuscle) { muscle in
                MuscleTrendSheet(muscle: muscle, weeks: viewModel.muscleTrend(for: muscle), target: viewModel.weeklySetTarget)
            }
            .errorAlert($viewModel.errorMessage)
        }
        .task {
            await viewModel.load()
            await viewModel.loadBodyComposition()
        }
        // ヘルスケアアプリで値や許可を変えて戻ってきたときに反映する。
        .onChange(of: scenePhase) { _, phase in
            guard phase == .active else { return }
            Task { await viewModel.loadBodyComposition() }
        }
    }

    @ViewBuilder
    private var content: some View {
        if viewModel.hasAnyWorkouts {
            AnalyticsHeadlineCard(viewModel: viewModel)
            RecentRecordsSection(records: viewModel.recentRecords)
            VStack(alignment: .leading, spacing: 0) {
                KeyExercisesSection(items: viewModel.keyExercises)
                BannerAdSection()
            }
            if viewModel.hasWorkoutsInPeriod {
                WeeklyCountSection(weeks: viewModel.weeks, goal: viewModel.weeklyGoal, achievement: viewModel.achievement)
                MuscleBalanceSection(rows: viewModel.muscleRows, target: viewModel.weeklySetTarget) { trendMuscle = $0 }
                if let summary = viewModel.summary {
                    TotalsSection(summary: summary, previous: viewModel.previousSummary)
                }
            }
            BodyCompositionSection(state: viewModel.bodyComposition) {
                Task { await viewModel.connectHealth() }
            }
        } else if viewModel.hasLoaded {
            ContentUnavailableView(
                "No Data Yet",
                systemImage: "chart.line.uptrend.xyaxis",
                description: Text("Finish a workout and your progress will show up here.")
            )
            .padding(.top, Spacing.xxl)
        }
    }

    // スクロールしても期間がどこまで効くか分かるよう、切り替えを上に残す（Issue #84）。
    private var periodBar: some View {
        AnalyticsPeriodPicker(selection: Binding(
            get: { viewModel.period },
            set: { period in Task { await viewModel.select(period: period) } }
        ))
        .padding(.horizontal, Spacing.l)
        .padding(.vertical, Spacing.s)
        // 大きな文字ではメニューの幅に縮むため、背景が左右まで届くように広げる。
        .frame(maxWidth: .infinity)
    }

    @ViewBuilder
    private func destination(_ route: AnalyticsRoute) -> some View {
        switch route {
        case .exercise(let id):
            ExerciseAnalyticsView(
                viewModel: viewModel.exerciseViewModel(for: id),
                onPinChanged: { Task { await viewModel.load() } }
            )
        case .allExercises:
            ExerciseListView(items: viewModel.allExercises)
        case .workout(let id):
            WorkoutDetailView(viewModel: makeDetailViewModel(id), onDeleted: onChanged, onResumed: onOpenWorkout)
        }
    }
}

extension Muscle: Identifiable {
    var id: String { rawValue }
}

private extension View {
    /// iOS 26 の safeAreaBar は、大見出しが広がる途中で位置を押し戻して画面を揺らし、見出しもぼかした（Issue #162）。
    /// 代わりに背景を敷く。上へ広げると大見出しを隠すため、帯の中だけにとどめ、見出し側は toolbarBackground に任せる。
    @ViewBuilder
    func pinnedToTop(isShown: Bool, colorScheme: ColorScheme, @ViewBuilder bar: () -> some View) -> some View {
        if #available(iOS 26, *) {
            safeAreaInset(edge: .top, spacing: 0) {
                if isShown { bar().background(Color.liftraBackground, ignoresSafeAreaEdges: []) }
            }
            .toolbarBackground(Color.liftraBackground, for: .navigationBar)
            // 指定しないと、背景で隠れた黒いカードに合わせて見出しと時計が白くなり、明るい画面で読めない。
            .toolbarColorScheme(colorScheme, for: .navigationBar)
        } else {
            safeAreaInset(edge: .top, spacing: 0) {
                if isShown { bar().background(.bar, ignoresSafeAreaEdges: []) }
            }
        }
    }
}
