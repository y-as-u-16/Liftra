import Charts
import SwiftUI

/// 種目ページ（Issue #84, #81）。
struct ExerciseAnalyticsView: View {
    @State var viewModel: ExerciseAnalyticsViewModel
    let onPinChanged: () -> Void

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.xl) {
                AnalyticsPeriodPicker(selection: Binding(
                    get: { viewModel.period },
                    set: { viewModel.select(period: $0) }
                ))

                if viewModel.hasLoaded {
                    ExerciseProgressCard(viewModel: viewModel)
                    if let weeks = viewModel.weeksSinceBest {
                        StagnationText(weeks: weeks)
                    }
                    ExerciseBestsSection(bests: viewModel.bests)
                    ExerciseVolumeSection(points: viewModel.points)
                    ExerciseRecentSection(points: viewModel.recentPoints)
                }
            }
            .padding(.horizontal, Spacing.l)
            .padding(.bottom, Spacing.xl)
        }
        .background(Color.liftraBackground)
        .navigationTitle(Text(verbatim: viewModel.exerciseName))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    Task {
                        let wasPinned = viewModel.isPinned
                        await viewModel.togglePin()
                        onPinChanged()
                        guard viewModel.isPinned != wasPinned else { return }
                        AccessibilityNotification.Announcement(viewModel.isPinned ? String(localized: "Pinned to Overview") : String(localized: "Unpinned from Overview")).post()
                    }
                } label: {
                    Label(
                        viewModel.isPinned ? "Unpin from Overview" : "Pin to Overview",
                        systemImage: viewModel.isPinned ? "pin.fill" : "pin"
                    )
                }
            }
        }
        .errorAlert($viewModel.errorMessage)
        .task { await viewModel.load() }
    }
}

private struct ExerciseBestsSection: View {
    let bests: ExerciseBests

    var body: some View {
        let rows: [(LocalizedStringResource, ProgressMetric, ExerciseBests.Best)] = [
            ("Top Weight", .maxWeight, bests.topWeight),
            ("Least Assistance", .leastAssistance, bests.leastAssistance),
            ("Est. 1RM", .estimatedOneRepMax, bests.estimatedOneRepMax),
            ("Most Reps", .maxReps, bests.mostReps),
        ].compactMap { title, metric, best in best.map { (title, metric, $0) } }
        VStack(alignment: .leading, spacing: Spacing.m) {
            SectionLabel(title: "Personal Bests")
            VStack(spacing: 0) {
                ForEach(rows.indices, id: \.self) { index in
                    let (title, metric, best) = rows[index]
                    NavigationLink(value: AnalyticsRoute.workout(best.workoutID)) {
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(title).font(.body.weight(.semibold))
                                Text(WorkoutFormat.shortDate(best.date))
                                    .font(.subheadline)
                                    .foregroundStyle(Color.liftraSecondaryText)
                            }
                            Spacer()
                            VStack(alignment: .trailing, spacing: 2) {
                                Text(verbatim: "\(metric.format(best.value)) \(metric.unit)")
                                    .font(.liftraNumber(.body))
                                if metric != .maxWeight, let set = best.set.flatMap(SetText.make) {
                                    Text(verbatim: set)
                                        .font(.caption.monospacedDigit())
                                        .foregroundStyle(Color.liftraSecondaryText)
                                }
                            }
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
                    .accessibilityHint(Text("Opens that workout"))
                    if index < rows.count - 1 { Divider() }
                }
            }
            .liftraCard()
        }
    }
}

/// 種目別の総挙上量と、1セットあたりの平均回数の推移（Issue #81）。
private struct ExerciseVolumeSection: View {
    let points: [ExerciseProgressPoint]

    var body: some View {
        let volumes = points.filter { $0.volumeKg > 0 }
        let reps = points.compactMap { point in point.averageRepsPerSet.map { (point.date, $0) } }
        if !volumes.isEmpty || !reps.isEmpty {
            VStack(alignment: .leading, spacing: Spacing.m) {
                SectionLabel(title: "Volume and Reps")
                VStack(alignment: .leading, spacing: Spacing.l) {
                    if !volumes.isEmpty {
                        chartTitle("Total weight per week", caption: "Weight × reps, added up")
                        Chart(volumes, id: \.workoutID) { point in
                            BarMark(x: .value("Week", point.date, unit: .weekOfYear), y: .value("kg", point.volumeKg))
                                .foregroundStyle(Color.liftraInk)
                                .accessibilityLabel(Text(point.date.formatted(.dateTime.month().day())))
                                .accessibilityValue(Text(verbatim: "\(WorkoutFormat.volume(point.volumeKg).value) \(WorkoutFormat.volume(point.volumeKg).unit)"))
                        }
                        .chartYAxis { AxisMarks(values: .automatic(desiredCount: 3)) }
                        .chartYAxisLabel("kg")
                        .frame(height: 120)
                    }
                    if !reps.isEmpty {
                        chartTitle("Average reps per set", caption: nil)
                        Chart(reps, id: \.0) { date, average in
                            LineMark(x: .value("Date", date), y: .value("reps", average))
                                .foregroundStyle(Color.liftraInk)
                                .interpolationMethod(.linear)
                            PointMark(x: .value("Date", date), y: .value("reps", average))
                                .foregroundStyle(Color.liftraInk)
                                .symbolSize(24)
                                .accessibilityLabel(Text(date.formatted(.dateTime.month().day())))
                                .accessibilityValue(Text("\(average.formatted(.number.precision(.fractionLength(1)))) reps"))
                        }
                        .chartYAxis { AxisMarks(values: .automatic(desiredCount: 3)) }
                        .frame(height: 100)
                    }
                }
                .liftraCard()
            }
        }
    }

    private func chartTitle(_ title: LocalizedStringResource, caption: LocalizedStringResource?) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(.subheadline.weight(.semibold))
            if let caption {
                Text(caption).font(.caption).foregroundStyle(Color.liftraSecondaryText)
            }
        }
    }
}

private struct ExerciseRecentSection: View {
    let points: [ExerciseProgressPoint]

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.m) {
            SectionLabel(title: "Recent Workouts")
            VStack(spacing: 0) {
                ForEach(points.indices, id: \.self) { index in
                    let point = points[index]
                    NavigationLink(value: AnalyticsRoute.workout(point.workoutID)) {
                        HStack(alignment: .firstTextBaseline) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(WorkoutFormat.shortDate(point.date)).font(.body.weight(.semibold))
                                Text(verbatim: SetText.summary(point.sets))
                                    .font(.subheadline.monospacedDigit())
                                    .foregroundStyle(Color.liftraSecondaryText)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                            Spacer()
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
                    .accessibilityHint(Text("Opens that workout"))
                    if index < points.count - 1 { Divider() }
                }
            }
            .liftraCard()
        }
    }
}
