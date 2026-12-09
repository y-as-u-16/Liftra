import Charts
import SwiftUI

/// ひとことまとめ（Issue #84）。数字の羅列より先に、期間の結論を言葉で出す。
struct AnalyticsHeadlineCard: View {
    let viewModel: AnalyticsViewModel

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.s) {
            Text(viewModel.period.title)
                .font(.caption.weight(.semibold))
                .foregroundStyle(Color.liftraSecondaryText)
            if viewModel.hasWorkoutsInPeriod {
                let achievement = viewModel.achievement
                if achievement.total > 0 {
                    Text("Hit your goal of \(viewModel.weeklyGoal) a week in \(achievement.achieved) of \(achievement.total) weeks")
                        .font(.title3.weight(.bold))
                } else {
                    Text("\(viewModel.summary?.workoutCount ?? 0) workouts so far this week")
                        .font(.title3.weight(.bold))
                }
                if let gain = viewModel.biggestGain, let change = gain.change {
                    Text(verbatim: "\(gain.exerciseName)  \(String(localized: gain.metric.title)) \(gain.metric.formatChange(change)) \(gain.metric.unit)")
                        .font(.headline)
                }
            } else {
                Text("No workouts in this period. Pick a longer period to see more.")
                    .font(.headline)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .fixedSize(horizontal: false, vertical: true)
        .liftraCard()
        .accessibilityElement(children: .combine)
    }
}

struct RecentRecordsSection: View {
    let records: [PersonalRecordEvent]

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.m) {
            SectionLabel(title: "Recent Personal Records")
            if records.isEmpty {
                Text("Beat a past best and it will show up here.")
                    .foregroundStyle(Color.liftraSecondaryText)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .liftraCard()
            } else {
                VStack(spacing: 0) {
                    ForEach(records.indices, id: \.self) { index in
                        let record = records[index]
                        NavigationLink(value: AnalyticsRoute.exercise(record.exerciseID)) {
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(verbatim: record.exerciseName).font(.body.weight(.semibold))
                                    Text(WorkoutFormat.shortDate(record.date))
                                        .font(.subheadline)
                                        .foregroundStyle(Color.liftraSecondaryText)
                                }
                                Spacer()
                                Text(verbatim: SetText.make(LoggedSetValue(weightKg: record.weightKg, reps: record.reps)) ?? "—")
                                    .font(.liftraNumber(.body))
                                Image(systemName: "chevron.right")
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(Color.liftraTertiary)
                                    .accessibilityHidden(true)
                            }
                            .padding(.vertical, Spacing.s)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityElement(children: .combine)
                        .accessibilityHint(Text("Shows this exercise's progress"))
                        if index < records.count - 1 { Divider() }
                    }
                }
                .liftraCard()
            }
        }
    }
}

/// 主要種目のカード（Issue #84）。ピン留めした種目、無ければ記録の多い種目。
struct KeyExercisesSection: View {
    let items: [AnalyticsExerciseItem]

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.m) {
            SectionLabel(title: "Key Exercises")
            ForEach(items) { item in
                NavigationLink(value: AnalyticsRoute.exercise(item.id)) {
                    KeyExerciseCard(item: item)
                }
                .buttonStyle(.plain)
            }
            NavigationLink(value: AnalyticsRoute.allExercises) {
                HStack(spacing: Spacing.xs) {
                    Text("All Exercises")
                    Image(systemName: "chevron.right").font(.caption.weight(.semibold))
                }
                .font(.subheadline.weight(.semibold))
                .frame(maxWidth: .infinity, minHeight: Layout.minTapTarget, alignment: .trailing)
            }
        }
    }
}

private struct KeyExerciseCard: View {
    let item: AnalyticsExerciseItem
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: Spacing.m))
            : AnyLayout(HStackLayout(alignment: .center, spacing: Spacing.m))
        layout {
            ExerciseSummaryText(item: item)
            if item.trend.values.count >= 2 {
                Sparkline(values: item.trend.values)
                    .frame(width: dynamicTypeSize.isAccessibilitySize ? nil : 96, height: 48)
                    .accessibilityHidden(true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
        .liftraCard()
        .accessibilityElement(children: .combine)
        .accessibilityHint(Text("Shows this exercise's progress"))
    }
}

/// 種目名・最新値・期間の増減・停滞。主要種目のカードと「すべての種目」で使う。
struct ExerciseSummaryText: View {
    let item: AnalyticsExerciseItem

    var body: some View {
        let trend = item.trend
        VStack(alignment: .leading, spacing: Spacing.xs) {
            HStack(spacing: Spacing.xs) {
                Text(verbatim: trend.exerciseName).font(.body.weight(.semibold))
                if item.isPinned {
                    Image(systemName: "pin.fill")
                        .font(.caption)
                        .foregroundStyle(Color.liftraSecondaryText)
                        .accessibilityLabel(Text("Pinned"))
                }
            }
            if let latest = trend.latest {
                HStack(alignment: .firstTextBaseline, spacing: Spacing.xs) {
                    MetricText(value: trend.metric.format(latest), unit: trend.metric.unit, valueFont: .liftraNumber(.title2, weight: .bold))
                    Text(trend.metric.title)
                        .font(.caption)
                        .foregroundStyle(Color.liftraSecondaryText)
                }
            }
            if let change = trend.change {
                ChangeLabel(change: change, metric: trend.metric, comparison: "since the first workout in this period")
            } else if trend.values.isEmpty {
                Text("No workouts in this period")
                    .font(.subheadline)
                    .foregroundStyle(Color.liftraSecondaryText)
            }
            if let weeks = item.weeksSinceBest {
                StagnationText(weeks: weeks)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct Sparkline: View {
    let values: [Double]

    var body: some View {
        let low = values.min() ?? 0
        let high = values.max() ?? 1
        let padding = max((high - low) * 0.1, 0.5)
        Chart(values.indices, id: \.self) { index in
            LineMark(x: .value("Index", index), y: .value("Value", values[index]))
                .foregroundStyle(Color.liftraInk)
                .interpolationMethod(.linear)
        }
        .chartYScale(domain: (low - padding)...(high + padding))
        .chartXAxis(.hidden)
        .chartYAxis(.hidden)
    }
}

struct WeeklyCountSection: View {
    let weeks: [TrainingWeeks.Week]
    let goal: Int
    let achievement: WeeklyGoalAchievement

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.m) {
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .firstTextBaseline) {
                    SectionLabel(title: "Workouts per Week")
                    Spacer()
                    caption
                }
                VStack(alignment: .leading, spacing: Spacing.xs) {
                    SectionLabel(title: "Workouts per Week")
                    caption
                }
            }
            Chart {
                ForEach(weeks, id: \.start) { week in
                    BarMark(x: .value("Week", week.start, unit: .weekOfYear), y: .value("Workouts", week.count))
                        .foregroundStyle(week.count >= goal ? Color.liftraInk : Color.liftraTertiary)
                        .accessibilityLabel(Text(week.start.formatted(.dateTime.month().day())))
                        .accessibilityValue(week.count >= goal
                            ? Text("\(week.count) workouts") + Text(verbatim: ", ") + Text("Goal reached")
                            : Text("\(week.count) workouts"))
                }
                RuleMark(y: .value("Goal", goal))
                    .foregroundStyle(Color.liftraTertiary)
                    .lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 4]))
            }
            .chartYAxis { AxisMarks(values: .automatic(desiredCount: 3)) }
            .frame(height: 140)
            .liftraCard()
        }
    }

    private var caption: some View {
        Text("Goal \(goal) · reached \(achievement.achieved) of \(achievement.total) weeks")
            .font(.caption)
            .foregroundStyle(Color.liftraSecondaryText)
    }
}

/// 期間の合計（Issue #84）。単独では大きさが分からないので、前の期間との差を添える。
struct TotalsSection: View {
    let summary: TrainingSummary
    let previous: TrainingSummary?
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        let volume = WorkoutFormat.volume(summary.volumeKg)
        let tiles = [
            tile("Workout Count", value: "\(summary.workoutCount)", unit: "", difference: previous.map { difference(Double(summary.workoutCount - $0.workoutCount)) }),
            tile("Total Sets", value: "\(summary.workingSetCount)", unit: "", difference: previous.map { difference(Double(summary.workingSetCount - $0.workingSetCount)) }),
            tile("Total Weight", value: volume.value, unit: volume.unit, difference: previous.map { volumeDifference(summary.volumeKg - $0.volumeKg) }),
        ]
        VStack(alignment: .leading, spacing: Spacing.m) {
            SectionLabel(title: "Totals")
            if dynamicTypeSize.isAccessibilitySize {
                VStack(spacing: Spacing.m) { ForEach(tiles.indices, id: \.self) { tiles[$0] } }
            } else {
                HStack(alignment: .top, spacing: Spacing.m) { ForEach(tiles.indices, id: \.self) { tiles[$0] } }
            }
            Text(previous == nil ? "Total weight is weight × reps, added up." : "Total weight is weight × reps, added up. Differences are against the same number of months just before.")
                .font(.footnote)
                .foregroundStyle(Color.liftraSecondaryText)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func difference(_ value: Double) -> String {
        value == 0 ? "±0" : "\(value > 0 ? "+" : "−")\(Int(abs(value)))"
    }

    private func volumeDifference(_ kg: Double) -> String {
        let volume = WorkoutFormat.volume(abs(kg))
        guard volume.value != WorkoutFormat.volume(0).value else { return "±0" }
        return "\(kg > 0 ? "+" : "−")\(volume.value) \(volume.unit)"
    }

    private func tile(_ title: LocalizedStringResource, value: String, unit: String, difference: String?) -> AnyView {
        AnyView(
            VStack(alignment: .leading, spacing: Spacing.xs) {
                Text(title)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Color.liftraSecondaryText)
                MetricText(value: value, unit: unit, valueFont: .liftraNumber(.title3, weight: .bold))
                    .lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : 1)
                    .minimumScaleFactor(dynamicTypeSize.isAccessibilitySize ? 1 : 0.6)
                if let difference {
                    Text("\(difference) vs previous")
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(Color.liftraSecondaryText)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .liftraCard()
            .accessibilityElement(children: .combine)
        )
    }
}

/// 概観と種目ページで同じ期間の切り替え。大きな文字では区切りの中に収まらないのでメニューにする。
struct AnalyticsPeriodPicker: View {
    @Binding var selection: AnalyticsPeriod
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        let picker = Picker("Period", selection: $selection) {
            ForEach(AnalyticsPeriod.allCases, id: \.self) { period in
                Text(period.shortTitle).tag(period)
            }
        }
        if dynamicTypeSize.isAccessibilitySize {
            picker.pickerStyle(.menu)
        } else {
            picker.pickerStyle(.segmented)
        }
    }
}
