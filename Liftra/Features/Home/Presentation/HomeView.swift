import SwiftUI

/// ホームは「これから」。開始口は主ボタン1つとメニュー1つにまとめる（docs/ui-spec-phase4.md 3.1）。
struct HomeView: View {
    @Bindable var viewModel: HomeViewModel
    let makeDetailViewModel: (UUID) -> WorkoutDetailViewModel
    let onChanged: () -> Void
    let onOpenMenu: () -> Void
    let onOpenWorkout: () -> Void
    @State private var settings: SettingsViewModel?
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: Spacing.xl) {
                    header
                    startCard
                    if let summary = viewModel.summary {
                        WeeklySummaryCard(summary: summary) { goal in Task { await viewModel.setWeeklyGoal(goal) } }
                    }
                    if let muscleMap = viewModel.muscleMap {
                        MuscleMapSection(
                            summary: muscleMap,
                            onPeriodChange: { period in Task { await viewModel.setMuscleMapPeriod(period) } },
                            onTargetChange: { target in Task { await viewModel.setWeeklySetTarget(target) } }
                        )
                    }
                    setUpSplitCard
                    lastWorkoutSection
                }
                .padding(.horizontal, Spacing.l)
                .padding(.bottom, Spacing.xl)
            }
            .background(Color.liftraBackground)
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(for: UUID.self) { id in
                WorkoutDetailView(viewModel: makeDetailViewModel(id)) { onChanged() }
            }
            .errorAlert($viewModel.errorMessage)
        }
        .task { await viewModel.load() }
    }

    private func open(_ workout: Workout?) {
        if workout != nil { onOpenWorkout() }
    }

    private var header: some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: Spacing.xs) {
                Text(Date.now.formatted(.dateTime.weekday(.wide).month(.wide).day()))
                    .font(.footnote.weight(.semibold))
                    .textCase(.uppercase)
                    .foregroundStyle(Color.liftraSecondaryText)
                Text("Workout")
                    .font(.largeTitle.bold())
                    .accessibilityAddTraits(.isHeader)
            }
            Spacer()
            Button("Settings", systemImage: "gearshape") { settings = viewModel.makeSettingsViewModel() }
                .labelStyle(.iconOnly)
                .font(.title3)
                .frame(minWidth: 44, minHeight: 44)
                .contentShape(.rect)
        }
        .padding(.top, Spacing.l)
        .sheet(item: $settings) { SettingsView(viewModel: $0) }
    }

    @ViewBuilder
    private var startCard: some View {
        if let active = viewModel.activeWorkout {
            VStack(alignment: .leading, spacing: Spacing.m) {
                VStack(alignment: .leading, spacing: Spacing.xs) {
                    SectionLabel(title: "In Progress")
                    Text(active.name).font(.title3.bold())
                    Text("\(active.completedSetCount) sets")
                        .font(.subheadline.monospacedDigit())
                        .foregroundStyle(Color.liftraSecondaryText)
                }
                Button {
                    Task { open(await viewModel.startOrResume()) }
                } label: {
                    Label("Resume Workout", systemImage: "play.fill")
                }
                .buttonStyle(.liftraPrimary)
                .disabled(viewModel.isBusy)
            }
            .liftraCard()
        } else {
            VStack(alignment: .leading, spacing: Spacing.m) {
                startCardTitle
                // 大きい文字で横に並べると主ボタンのメニュー名が切れるため縦に積む。
                startButtonsLayout {
                    primaryStartButton
                    if viewModel.hasOtherWaysToStart {
                        otherStartMenu
                    }
                }
            }
            .liftraCard()
            .disabled(viewModel.isBusy)
        }
    }

    @ViewBuilder
    private var startCardTitle: some View {
        VStack(alignment: .leading, spacing: Spacing.xs) {
            if !viewModel.prefersFreeStart, let next = viewModel.nextRoutine {
                SectionLabel(title: "Up Next")
                Text(next.name).font(.title3.bold())
                Group {
                    if let date = viewModel.split.lastPerformed(next) {
                        Text("Last done: \(date.formatted(.relative(presentation: .named)))")
                    } else if viewModel.split.isNeverPerformed(next) {
                        Text("Not done yet")
                    }
                }
                .font(.subheadline)
                .foregroundStyle(Color.liftraSecondaryText)
            } else {
                SectionLabel(title: "Today")
                Text("Pick exercises as you go").font(.title3.bold())
                Group {
                    if let last = viewModel.lastWorkout {
                        Text("Last workout: \(last.startedAt.formatted(.relative(presentation: .named)))")
                    } else {
                        Text("Tap Start, then add your first exercise.")
                    }
                }
                .font(.subheadline)
                .foregroundStyle(Color.liftraSecondaryText)
            }
        }
    }

    @ViewBuilder
    private var primaryStartButton: some View {
        if !viewModel.prefersFreeStart, let next = viewModel.nextRoutine {
            Button {
                Task { open(await viewModel.start(next)) }
            } label: {
                Label("Start \(next.name)", systemImage: "play.fill")
                    .lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : 1)
            }
            .buttonStyle(.liftraPrimary)
        } else {
            Button {
                Task { open(await viewModel.startOrResume()) }
            } label: {
                Label("Start Workout", systemImage: "play.fill")
            }
            .buttonStyle(.liftraPrimary)
        }
    }

    private var startButtonsLayout: AnyLayout {
        dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: Spacing.s))
            : AnyLayout(HStackLayout(spacing: Spacing.s))
    }

    private var otherStartMenu: some View {
        Menu {
            if !viewModel.routines.isEmpty {
                Section("Start Another Menu") {
                    ForEach(viewModel.routines) { routine in
                        Button(routine.name) {
                            Task { open(await viewModel.start(routine)) }
                        }
                    }
                }
            }
            // 主ボタンがすでに「メニューなしで開始」なら、同じものを重ねない。
            if !viewModel.prefersFreeStart {
                Button("Start without a menu", systemImage: "plus") {
                    Task { open(await viewModel.startOrResume()) }
                }
            }
        } label: {
            // 「⌄」だけでは何が出るのか分からなかったため、言葉を添える。
            Label("Others", systemImage: "chevron.down")
                .labelStyle(.titleAndIcon)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Color.primary)
                .padding(.horizontal, Spacing.m)
                .frame(maxWidth: dynamicTypeSize.isAccessibilitySize ? .infinity : nil, minHeight: Layout.primaryButtonHeight)
                .background(Color.liftraSurfaceSunken, in: RoundedRectangle(cornerRadius: Radius.control, style: .continuous))
        }
    }

    /// 編集はメニュータブに集めた（Issue #32）。まだ無い人にだけ、作る場所を案内する。
    @ViewBuilder
    private var setUpSplitCard: some View {
        if viewModel.routines.isEmpty {
            VStack(alignment: .leading, spacing: Spacing.s) {
                SectionLabel(title: "My Split")
                VStack(alignment: .leading, spacing: Spacing.m) {
                    Text("Register your own split, like Chest Day → Back Day → Leg Day.")
                        .foregroundStyle(Color.liftraSecondaryText)
                    Button("Set Up in Menu", systemImage: "list.bullet.rectangle", action: onOpenMenu)
                        .font(.subheadline.weight(.semibold))
                        .frame(minHeight: Layout.minTapTarget)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .liftraCard()
            }
        }
    }

    @ViewBuilder
    private var lastWorkoutSection: some View {
        if let last = viewModel.lastWorkout {
            VStack(alignment: .leading, spacing: Spacing.s) {
                SectionLabel(title: "Last Workout")
                NavigationLink(value: last.id) {
                    HStack {
                        WorkoutSummaryRow(workout: last)
                        Image(systemName: "chevron.right")
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(Color.liftraTertiary)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .liftraCard()
            }
        }
    }
}

private struct WeeklySummaryCard: View {
    let summary: WeeklySummary
    let onGoalChange: (Int) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.m) {
            HStack {
                SectionLabel(title: "This Week")
                Spacer()
                goalMenu
            }
            VStack(alignment: .leading, spacing: Spacing.m) {
                HStack(alignment: .firstTextBaseline, spacing: Spacing.s) {
                    Text("\(summary.workoutCount) / \(summary.goal)")
                        .font(.liftraNumber(.largeTitle, weight: .bold))
                    Text("Workouts")
                        .foregroundStyle(Color.liftraSecondaryText)
                }
                HStack {
                    ForEach(summary.weekdays, id: \.self) { weekday in
                        WeekdayDot(
                            weekday: weekday,
                            isTrained: summary.trainedWeekdays.contains(weekday),
                            isToday: Calendar.autoupdatingCurrent.component(.weekday, from: .now) == weekday
                        )
                        .frame(maxWidth: .infinity)
                    }
                }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text("This week: \(summary.workoutCount) of \(summary.goal) workouts"))
        }
        .liftraCard()
    }

    /// 分割の数と週に行く回数は別物（2分割を週4回など）なので、目標は利用者が選ぶ。
    private var goalMenu: some View {
        Menu {
            Picker("Weekly Goal", selection: Binding(get: { summary.goal }, set: onGoalChange)) {
                ForEach(Array(WeeklySummary.goalRange), id: \.self) { goal in
                    Text("\(goal) per week").tag(goal)
                }
            }
        } label: {
            HStack(spacing: Spacing.xs) {
                Label("Goal: \(summary.goal) a week", systemImage: "target")
                Image(systemName: "chevron.up.chevron.down")
                    .font(.caption.weight(.semibold))
                    .accessibilityHidden(true)
            }
            .font(.subheadline.weight(.semibold))
            .frame(minHeight: Layout.minTapTarget)
        }
        .accessibilityHint(Text("Changes how many workouts you aim for each week."))
    }
}

/// 意味はカレンダーとそろえる。黒＝やった日、朱の輪＝今日。
private struct WeekdayDot: View {
    let weekday: Int
    let isTrained: Bool
    let isToday: Bool

    var body: some View {
        VStack(spacing: Spacing.xs) {
            Text(Calendar.autoupdatingCurrent.veryShortWeekdaySymbols[weekday - 1])
                .font(.caption2.weight(.semibold))
                .foregroundStyle(isToday ? Color.liftraVoiceText : Color.liftraSecondaryText)
            Circle()
                .fill(isTrained ? Color.liftraInk : Color.liftraHairline)
                .frame(width: 12, height: 12)
                .padding(3)
                .overlay {
                    if isToday {
                        Circle().strokeBorder(Color.liftraVoiceText, lineWidth: 2)
                    }
                }
        }
    }
}

struct WorkoutSummaryRow: View {
    let workout: Workout
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(workout.name)
                    .font(.body.weight(.semibold))
                if let names = WorkoutFormat.exerciseNames(workout) {
                    Text(names)
                        .font(.subheadline)
                        .lineLimit(dynamicTypeSize.isAccessibilitySize ? 3 : 1)
                }
                Text(WorkoutFormat.summary(workout))
                    .font(.subheadline.monospacedDigit())
                    .foregroundStyle(Color.liftraSecondaryText)
            }
            Spacer()
            Text(WorkoutFormat.shortDate(workout.startedAt))
                .font(.subheadline)
                .foregroundStyle(Color.liftraSecondaryText)
        }
        .padding(.vertical, Spacing.s)
        .accessibilityElement(children: .combine)
    }
}
