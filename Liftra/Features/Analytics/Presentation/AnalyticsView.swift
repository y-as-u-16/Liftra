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

    @State private var path: [AnalyticsRoute] = []
    @State private var trendMuscle: Muscle?
    @State private var scrollPosition = ScrollPosition(edge: .top)
    @Environment(\.scenePhase) private var scenePhase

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
            .pinnedToTop(isShown: viewModel.hasAnyWorkouts) { periodBar }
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
            KeyExercisesSection(items: viewModel.keyExercises)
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
        Picker("Period", selection: Binding(
            get: { viewModel.period },
            set: { period in Task { await viewModel.select(period: period) } }
        )) {
            ForEach(AnalyticsPeriod.allCases, id: \.self) { period in
                Text(period.shortTitle).tag(period)
            }
        }
        .pickerStyle(.segmented)
        .padding(.horizontal, Spacing.l)
        .padding(.vertical, Spacing.s)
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
            WorkoutDetailView(viewModel: makeDetailViewModel(id), onDeleted: onChanged)
        }
    }
}

extension Muscle: Identifiable {
    var id: String { rawValue }
}

private extension View {
    /// iOS 26 は safeAreaBar でスクロールの縁のぼかしに任せる。背景を敷くと大見出しの上まで広がって見出しを隠した。
    @ViewBuilder
    func pinnedToTop(isShown: Bool, @ViewBuilder bar: () -> some View) -> some View {
        if #available(iOS 26, *) {
            safeAreaBar(edge: .top) { if isShown { bar() } }
        } else {
            safeAreaInset(edge: .top, spacing: 0) {
                if isShown { bar().background(.bar, ignoresSafeAreaEdges: []) }
            }
        }
    }
}
