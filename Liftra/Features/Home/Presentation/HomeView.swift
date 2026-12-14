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
                VStack(alignment: .leading, spacing: 0) {
                    header
                    TrainingPanel { startCard }
                    if let summary = viewModel.summary {
                        WeeklySummaryCard(summary: summary) { goal in Task { await viewModel.setWeeklyGoal(goal) } }
                    }
                }
                .background(Color.liftraSurface)
                VStack(alignment: .leading, spacing: Spacing.l) {
                    setUpSplitCard
                    if let muscleMap = viewModel.muscleMap {
                        MuscleMapSection(
                            summary: muscleMap,
                            onPeriodChange: { period in Task { await viewModel.setMuscleMapPeriod(period) } },
                            onTargetChange: { target in Task { await viewModel.setWeeklySetTarget(target) } }
                        )
                    }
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
        HStack(spacing: Spacing.s) {
            Image(.launchMark)
                .resizable().scaledToFit().frame(width: 39)
                .accessibilityHidden(true)
            Text(verbatim: "LIFTRA")
                .font(.title2.weight(.black).italic().width(.expanded))
                .tracking(-0.8)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .accessibilityAddTraits(.isHeader)
            Spacer()
            Text(Date.now.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day()))
                .font(.footnote.weight(.semibold))
                .textCase(.uppercase)
                .foregroundStyle(Color.liftraSecondaryText)
            Button("Settings", systemImage: "gearshape") { settings = viewModel.makeSettingsViewModel() }
                .labelStyle(.iconOnly)
                .font(.title3)
                .frame(minWidth: 44, minHeight: 44)
                .contentShape(.circle)
                .liftraGlass(in: Circle(), isInteractive: true)
        }
        .padding(.leading, 18)
        .padding(.trailing, 10)
        .padding(.vertical, Spacing.s)
        .sheet(item: $settings) { SettingsView(viewModel: $0) }
    }

    @ScaledMetric(relativeTo: .largeTitle) private var titleSize = 46

    private var workoutTitle: Font {
        .system(size: titleSize, weight: .black).width(.condensed)
    }

    @ViewBuilder
    private var startCard: some View {
        if let active = viewModel.activeWorkout {
            VStack(alignment: .leading, spacing: Spacing.m) {
                VStack(alignment: .leading, spacing: Spacing.xs) {
                    panelLabel("In Progress")
                    Text(active.name).font(workoutTitle)
                    Text("\(active.completedSetCount) sets")
                        .font(.subheadline.monospacedDigit())
                        .foregroundStyle(.white.opacity(0.8))
                }
                Button {
                    Task { open(await viewModel.startOrResume()) }
                } label: {
                    Label("Resume Workout", systemImage: "play.fill")
                }
                .buttonStyle(.liftraPrimary)
                .disabled(viewModel.isBusy)
            }
        } else {
            VStack(alignment: .leading, spacing: Spacing.xl) {
                startCardTitle
                // 大きい文字で横に並べると主ボタンのメニュー名が切れるため縦に積む。
                startButtonsLayout {
                    primaryStartButton
                    if viewModel.hasOtherWaysToStart {
                        otherStartMenu
                    }
                }
            }
            .disabled(viewModel.isBusy)
        }
    }

    private func panelLabel(_ title: LocalizedStringResource) -> some View {
        HStack(spacing: Spacing.s) {
            Image(systemName: "bolt.fill").foregroundStyle(Color.liftraVoice)
            Text(title).font(.footnote.bold()).textCase(.uppercase)
        }
        .accessibilityAddTraits(.isHeader)
    }

    private var startCardTitle: some View {
        VStack(alignment: .leading, spacing: Spacing.xs) {
            if !viewModel.prefersFreeStart, let next = viewModel.nextRoutine {
                panelLabel("Up Next")
                Text(next.name).font(workoutTitle)
                    .fixedSize(horizontal: false, vertical: true)
                Text("\(MuscleList(next.targetMuscles).text) · \(next.exercises.count) exercises")
                    .font(.subheadline.weight(.semibold))
                Group {
                    if let date = viewModel.split.lastPerformed(next) {
                        Text("Last done: \(date.formatted(.relative(presentation: .named)))")
                    } else if viewModel.split.isNeverPerformed(next) {
                        Text("Not done yet")
                    }
                }
                .font(.subheadline)
                .foregroundStyle(.white.opacity(0.78))
            } else {
                panelLabel("Today")
                Text("Pick exercises as you go").font(.title.bold())
                Group {
                    if let last = viewModel.lastWorkout {
                        Text("Last workout: \(last.startedAt.formatted(.relative(presentation: .named)))")
                    } else {
                        Text("Tap Start, then add your first exercise.")
                    }
                }
                .font(.subheadline)
                .foregroundStyle(.white.opacity(0.78))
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
                .foregroundStyle(.white)
                .padding(.horizontal, Spacing.m)
                .frame(maxWidth: dynamicTypeSize.isAccessibilitySize ? .infinity : nil, minHeight: Layout.primaryButtonHeight)
                .liftraGlass(isInteractive: true)
                // 写真の上に置くため、明るいモードでも暗いガラスにして白字を読めるようにする。
                .environment(\.colorScheme, .dark)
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
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        let layout = dynamicTypeSize >= .xxLarge
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: Spacing.s))
            : AnyLayout(HStackLayout(spacing: Spacing.s))
        VStack(spacing: Spacing.l) {
            layout {
                HStack(spacing: Spacing.m) {
                    TrainingRing(count: summary.workoutCount, goal: summary.goal)
                    VStack(alignment: .leading, spacing: 0) {
                        Text("This Week").font(.subheadline.bold())
                        HStack(alignment: .firstTextBaseline, spacing: Spacing.xs) {
                            Text(verbatim: "\(summary.workoutCount)")
                                .font(.liftraNumber(.largeTitle, weight: .heavy))
                            Text(verbatim: "/ \(summary.goal)")
                                .font(.liftraNumber(.title3))
                                .foregroundStyle(Color.liftraSecondaryText)
                            Text("Workouts").font(.subheadline)
                        }
                    }
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(Text("This week: \(summary.workoutCount) of \(summary.goal) workouts"))
                if dynamicTypeSize < .xxLarge { Spacer(minLength: 0) }
                goalMenu
            }
            HStack(spacing: Spacing.xs) {
                ForEach(summary.weekdays, id: \.self) { weekday in
                    WeekdayStamp(weekday: weekday, isTrained: summary.trainedWeekdays.contains(weekday))
                        .frame(maxWidth: .infinity)
                }
            }
            .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        }
        .padding(20)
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
            .font(.footnote.weight(.semibold))
            .padding(.horizontal, Spacing.m)
            .frame(minHeight: Layout.minTapTarget)
            .liftraGlass(isInteractive: true)
        }
        .accessibilityHint(Text("Changes how many workouts you aim for each week."))
    }
}

private struct WeekdayStamp: View {
    let weekday: Int
    let isTrained: Bool
    @Environment(\.calendar) private var calendar

    var body: some View {
        let now = Date.now
        let today = calendar.component(.weekday, from: now)
        let offset = (weekday - calendar.firstWeekday + 7) % 7 - (today - calendar.firstWeekday + 7) % 7
        let date = calendar.date(byAdding: .day, value: offset, to: now) ?? now
        VStack(spacing: 6) {
            Text(calendar.veryShortWeekdaySymbols[weekday - 1])
                .font(.caption.weight(.semibold))
                .foregroundStyle(today == weekday ? Color.liftraVoiceText : Color.liftraSecondaryText)
            Circle()
                .fill(isTrained ? Color.liftraInk : Color.clear)
                .overlay {
                    if today == weekday {
                        Circle().strokeBorder(Color.liftraVoice, lineWidth: 2)
                    }
                    Text(date, format: .dateTime.day())
                        .font(.liftraNumber(.callout, weight: .bold))
                        .foregroundStyle(isTrained ? Color.liftraOnPrimary : Color.liftraInk)
                        .minimumScaleFactor(0.65)
                        .lineLimit(1)
                        .padding(3)
                }
                .frame(maxWidth: 38)
                .aspectRatio(1, contentMode: .fit)
                .overlay(alignment: .bottomTrailing) {
                    if isTrained {
                        Image(systemName: "checkmark")
                            .font(.system(size: 8, weight: .black))
                            .foregroundStyle(Color.liftraOnVoice)
                            .frame(width: 14, height: 14)
                            .background(Color.liftraVoice, in: Circle())
                    }
                }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(date, format: .dateTime.month().day().weekday()))
        .accessibilityValue(isTrained ? Text("Workout saved") : Text(verbatim: ""))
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
