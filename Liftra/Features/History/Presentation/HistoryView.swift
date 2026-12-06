import SwiftUI

/// 履歴はカレンダーが主役。日付を選ぶと下の一覧がその日に絞られる（docs/ui-spec-phase4.md 3.2）。
struct HistoryView: View {
    @Bindable var viewModel: HistoryViewModel
    let makeDetailViewModel: (UUID) -> WorkoutDetailViewModel
    let onChanged: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: Spacing.xl) {
                    if let month = viewModel.month {
                        calendarCard(month)
                        MonthSummaryView(viewModel: viewModel, month: month)
                        workoutList(month)
                    }
                }
                .padding(.horizontal, Spacing.l)
                .padding(.bottom, Spacing.xl)
            }
            .background(Color.liftraBackground)
            .navigationTitle("History")
            .navigationDestination(for: UUID.self) { id in
                WorkoutDetailView(viewModel: makeDetailViewModel(id)) {
                    onChanged()
                }
            }
            .errorAlert($viewModel.errorMessage)
        }
        .task { await viewModel.load() }
    }

    private func calendarCard(_ month: TrainingMonth) -> some View {
        VStack(spacing: Spacing.m) {
            HStack {
                Text(month.interval.start.formatted(.dateTime.year().month(.wide)))
                    .font(.title3.bold())
                    .accessibilityAddTraits(.isHeader)
                Spacer()
                if !viewModel.isShowingCurrentMonth {
                    Button("Today") { Task { await viewModel.showToday() } }
                        .font(.subheadline.weight(.semibold))
                        .frame(minHeight: Layout.minTapTarget)
                }
                monthButton(systemImage: "chevron.left", label: "Previous Month", offset: -1)
                monthButton(systemImage: "chevron.right", label: "Next Month", offset: 1)
                    .disabled(viewModel.isShowingCurrentMonth)
            }
            MonthCalendarView(
                month: month,
                today: viewModel.today,
                selectedDay: viewModel.selectedDay,
                calendar: viewModel.calendar
            ) { day in
                withAnimation(reduceMotion ? nil : .snappy) { viewModel.select(day) }
            }
        }
        .liftraCard()
    }

    private func monthButton(systemImage: String, label: LocalizedStringResource, offset: Int) -> some View {
        Button {
            Task { await viewModel.showMonth(offset: offset) }
        } label: {
            Image(systemName: systemImage)
                .font(.body.weight(.semibold))
                .frame(width: Layout.minTapTarget, height: Layout.minTapTarget)
        }
        .accessibilityLabel(Text(label))
    }

    private func workoutList(_ month: TrainingMonth) -> some View {
        VStack(alignment: .leading, spacing: Spacing.s) {
            HStack {
                if let day = viewModel.selectedDay {
                    SectionLabel(title: "\(day.formatted(.dateTime.month(.abbreviated).day().weekday(.abbreviated)))")
                } else {
                    SectionLabel(title: "Workouts in \(month.interval.start.formatted(.dateTime.month(.wide)))")
                }
            }
            if viewModel.listedWorkouts.isEmpty {
                Text(viewModel.selectedDay == nil ? "No workouts this month." : "No workout on this day.")
                    .foregroundStyle(Color.liftraSecondaryText)
                    .liftraCard()
            } else {
                VStack(spacing: 0) {
                    ForEach(viewModel.listedWorkouts) { workout in
                        NavigationLink(value: workout.id) {
                            HStack {
                                WorkoutSummaryRow(workout: workout)
                                Image(systemName: "chevron.right")
                                    .font(.footnote.weight(.semibold))
                                    .foregroundStyle(Color.liftraTertiary)
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        if workout.id != viewModel.listedWorkouts.last?.id {
                            Divider()
                        }
                    }
                }
                .liftraCard()
            }
        }
    }
}

/// 月のまとめ。連続が途切れたら責めずに積み上げの数字を出す。
private struct MonthSummaryView: View {
    let viewModel: HistoryViewModel
    let month: TrainingMonth
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(spacing: Spacing.m))
            : AnyLayout(HStackLayout(spacing: Spacing.m))
        layout {
            stat(title: "Workout Count", value: "\(month.workoutCount)", unit: "")
            if viewModel.consecutiveWeeks > 0 {
                stat(title: "Week Streak", value: "\(viewModel.consecutiveWeeks)", unit: String(localized: "wk"))
            } else {
                stat(title: "All Time", value: "\(viewModel.totalWorkoutCount)", unit: "")
            }
        }
    }

    private func stat(title: LocalizedStringResource, value: String, unit: String) -> some View {
        VStack(alignment: .leading, spacing: Spacing.xs) {
            Text(title)
                .font(.caption.weight(.semibold))
                .foregroundStyle(Color.liftraSecondaryText)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            MetricText(value: value, unit: unit, valueFont: .liftraNumber(.title3, weight: .bold))
                .lineLimit(1)
                .minimumScaleFactor(0.6)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .liftraCard()
        .accessibilityElement(children: .combine)
    }
}
