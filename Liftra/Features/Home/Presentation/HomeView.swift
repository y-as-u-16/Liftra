import SwiftUI

struct HomeView: View {
    @Bindable var viewModel: HomeViewModel
    let onOpenWorkout: () -> Void
    @State private var splitViewModel: SplitViewModel?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: Spacing.xl) {
                    header
                    if let summary = viewModel.summary {
                        WeeklySummaryCard(summary: summary)
                    }
                    startButton
                    routinesSection
                    recentSection
                }
                .padding(.horizontal, Spacing.l)
                .padding(.bottom, Spacing.xl)
            }
            .background(Color.liftraBackground)
            .toolbar(.hidden, for: .navigationBar)
            .errorAlert($viewModel.errorMessage)
            .sheet(
                isPresented: Binding(get: { splitViewModel != nil }, set: { if !$0 { splitViewModel = nil } }),
                onDismiss: { Task { await viewModel.load() } }
            ) {
                if let splitViewModel {
                    SplitView(viewModel: splitViewModel)
                }
            }
        }
        .task { await viewModel.load() }
    }

    private func open(_ workout: Workout?) {
        if workout != nil { onOpenWorkout() }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: Spacing.xs) {
            Text(Date.now.formatted(.dateTime.weekday(.wide).month(.wide).day()))
                .font(.footnote.weight(.semibold))
                .textCase(.uppercase)
                .foregroundStyle(Color.liftraSecondaryText)
            Text("Workout")
                .font(.largeTitle.bold())
                .accessibilityAddTraits(.isHeader)
        }
        .padding(.top, Spacing.l)
    }

    @ViewBuilder
    private var startButton: some View {
        if let active = viewModel.activeWorkout {
            Button {
                Task { open(await viewModel.startOrResume()) }
            } label: {
                Label {
                    Text("Resume Workout · \(Text(active.startedAt, style: .timer))")
                } icon: {
                    Image(systemName: "play.fill")
                }
            }
            .buttonStyle(.liftraPrimary)
            .disabled(viewModel.isBusy)
        } else if let next = viewModel.nextRoutine {
            VStack(spacing: Spacing.s) {
                Button {
                    Task { open(await viewModel.start(next)) }
                } label: {
                    Label("Start \(next.name)", systemImage: "play.fill")
                }
                .buttonStyle(.liftraPrimary)
                Button("Start without a routine") {
                    Task { open(await viewModel.startOrResume()) }
                }
                .font(.subheadline.weight(.semibold))
                .frame(minHeight: Layout.minTapTarget)
            }
            .disabled(viewModel.isBusy)
        } else {
            Button {
                Task { open(await viewModel.startOrResume()) }
            } label: {
                Label("Start Workout", systemImage: "plus")
            }
            .buttonStyle(.liftraPrimary)
            .disabled(viewModel.isBusy)
        }
    }

    private var routinesSection: some View {
        VStack(alignment: .leading, spacing: Spacing.s) {
            HStack {
                SectionLabel(title: "My Split")
                Spacer()
                Button(viewModel.routines.isEmpty ? "Set Up" : "Edit") {
                    splitViewModel = viewModel.makeSplitViewModel()
                }
                .font(.subheadline.weight(.semibold))
                .frame(minHeight: Layout.minTapTarget)
            }
            if viewModel.routines.isEmpty {
                Text("Register your own split, like Chest Day → Back Day → Leg Day.")
                    .foregroundStyle(Color.liftraSecondaryText)
                    .liftraCard()
            } else {
                VStack(spacing: 0) {
                    ForEach(viewModel.routines) { routine in
                        Button {
                            Task { open(await viewModel.start(routine)) }
                        } label: {
                            RoutineRow(routine: routine, isNext: routine.id == viewModel.nextRoutine?.id)
                                .padding(.vertical, Spacing.s)
                        }
                        .buttonStyle(.plain)
                        .disabled(viewModel.isBusy || viewModel.activeWorkout != nil)
                        .accessibilityHint(Text("Starts a workout for this day."))
                        if routine.id != viewModel.routines.last?.id {
                            Divider()
                        }
                    }
                }
                .liftraCard()
            }
        }
    }

    private var recentSection: some View {
        VStack(alignment: .leading, spacing: Spacing.s) {
            SectionLabel(title: "Recent Workouts")
            if viewModel.recentWorkouts.isEmpty {
                Text("Your finished workouts will appear here.")
                    .foregroundStyle(Color.liftraSecondaryText)
                    .liftraCard()
            } else {
                VStack(spacing: 0) {
                    ForEach(viewModel.recentWorkouts) { workout in
                        WorkoutSummaryRow(workout: workout)
                        if workout.id != viewModel.recentWorkouts.last?.id {
                            Divider()
                        }
                    }
                }
                .liftraCard()
            }
        }
    }
}

private struct WeeklySummaryCard: View {
    let summary: WeeklySummary

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.m) {
            SectionLabel(title: "This Week")
            HStack(alignment: .firstTextBaseline, spacing: Spacing.s) {
                Text("\(summary.workoutCount) / \(summary.goal)")
                    .font(.liftraNumber(.largeTitle, weight: .bold))
                Text("Workouts")
                    .foregroundStyle(Color.liftraSecondaryText)
            }
            HStack {
                ForEach(summary.weekdays, id: \.self) { weekday in
                    WeekdayDot(weekday: weekday, isTrained: summary.trainedWeekdays.contains(weekday))
                        .frame(maxWidth: .infinity)
                }
            }
        }
        .liftraCard()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("This week: \(summary.workoutCount) of \(summary.goal) workouts"))
    }
}

private struct WeekdayDot: View {
    let weekday: Int
    let isTrained: Bool

    var body: some View {
        VStack(spacing: Spacing.xs) {
            Text(Calendar.autoupdatingCurrent.veryShortWeekdaySymbols[weekday - 1])
                .font(.caption2.weight(.semibold))
                .foregroundStyle(Color.liftraSecondaryText)
            Circle()
                .fill(isTrained ? Color.accentColor : Color.liftraSecondaryText.opacity(0.25))
                .frame(width: 8, height: 8)
        }
    }
}

struct WorkoutSummaryRow: View {
    let workout: Workout

    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(workout.name)
                    .font(.body.weight(.semibold))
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
