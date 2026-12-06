import Charts
import SwiftUI

struct AnalyticsView: View {
    @Bindable var viewModel: AnalyticsViewModel
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: Spacing.xl) {
                    Picker("Period", selection: Binding(
                        get: { viewModel.period },
                        set: { period in Task { await viewModel.select(period: period) } }
                    )) {
                        ForEach(AnalyticsPeriod.allCases, id: \.self) { period in
                            Text(period.shortTitle).tag(period)
                        }
                    }
                    .pickerStyle(.segmented)

                    if viewModel.hasWorkouts {
                        SummaryGrid(summary: viewModel.summary)
                        ProgressSection(viewModel: viewModel)
                        WeeklyCountSection(weeks: viewModel.weeks, goal: viewModel.weeklyGoal)
                        MuscleGroupSection(loads: viewModel.muscleLoads)
                        RecentRecordsSection(records: viewModel.recentRecords)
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
                .padding(.horizontal, Spacing.l)
                .padding(.bottom, Spacing.xl)
            }
            .background(Color.liftraBackground)
            .navigationTitle("Analytics")
            .navigationDestination(for: ExercisePickerRoute.self) { _ in
                ExercisePickerView(viewModel: viewModel)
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
}

struct ExercisePickerRoute: Hashable {}

extension AnalyticsPeriod {
    var shortTitle: LocalizedStringResource {
        switch self {
        case .oneMonth: "1M"
        case .threeMonths: "3M"
        case .sixMonths: "6M"
        case .oneYear: "1Y"
        case .all: "All"
        }
    }
}

extension ProgressMetric {
    var title: LocalizedStringResource {
        switch self {
        case .estimatedOneRepMax: "Est. 1RM"
        case .maxWeight: "Top Weight"
        case .maxReps: "Most Reps"
        }
    }

    var unit: String {
        self == .maxReps ? String(localized: "reps") : "kg"
    }

    func format(_ value: Double) -> String {
        switch self {
        case .maxReps: "\(Int(value))"
        case .estimatedOneRepMax: WorkoutFormat.estimate(value)
        case .maxWeight: WorkoutFormat.weight(value)
        }
    }
}

private struct SummaryGrid: View {
    let summary: TrainingSummary?
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        if let summary {
            let volume = WorkoutFormat.volume(summary.volumeKg)
            if dynamicTypeSize.isAccessibilitySize {
                VStack(spacing: Spacing.m) {
                    tile("Workout Count", "\(summary.workoutCount)", "")
                    tile("Time", WorkoutFormat.durationText(summary.duration), "")
                    tile("Sets", "\(summary.workingSetCount)", "")
                    tile("Total Weight", volume.value, volume.unit, note: "Weight × reps, added up")
                }
            } else {
                Grid(horizontalSpacing: Spacing.m, verticalSpacing: Spacing.m) {
                    GridRow {
                        tile("Workout Count", "\(summary.workoutCount)", "")
                        tile("Time", WorkoutFormat.durationText(summary.duration), "")
                    }
                    GridRow {
                        tile("Sets", "\(summary.workingSetCount)", "")
                        tile("Total Weight", volume.value, volume.unit, note: "Weight × reps, added up")
                    }
                }
            }
        }
    }

    private func tile(_ title: LocalizedStringResource, _ value: String, _ unit: String, note: LocalizedStringResource? = nil) -> some View {
        VStack(alignment: .leading, spacing: Spacing.xs) {
            Text(title)
                .font(.caption.weight(.semibold))
                .foregroundStyle(Color.liftraSecondaryText)
            MetricText(value: value, unit: unit, valueFont: .liftraNumber(.title2, weight: .bold))
                .lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : 1)
                .minimumScaleFactor(dynamicTypeSize.isAccessibilitySize ? 1 : 0.6)
            if let note {
                Text(note)
                    .font(.caption2)
                    .foregroundStyle(Color.liftraSecondaryText)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .liftraCard()
        .accessibilityElement(children: .combine)
    }
}

private struct ProgressSection: View {
    @Bindable var viewModel: AnalyticsViewModel
    @State private var selectedDate: Date?
    @State private var showsExplanation = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.m) {
            HStack(alignment: .firstTextBaseline) {
                SectionLabel(title: "Progress")
                Spacer()
                NavigationLink(value: ExercisePickerRoute()) {
                    HStack(spacing: Spacing.xs) {
                        Text(viewModel.selectedExercise?.exerciseName ?? "")
                            .lineLimit(1)
                        Image(systemName: "chevron.right").font(.caption.weight(.semibold))
                    }
                    .font(.subheadline.weight(.semibold))
                    .frame(minHeight: Layout.minTapTarget)
                }
                .accessibilityHint(Text("Choose another exercise"))
            }
            VStack(alignment: .leading, spacing: Spacing.m) {
                metricChips
                headline
                chart
                footer
            }
            .liftraCard()
        }
    }

    private var metricChips: some View {
        HStack(spacing: Spacing.s) {
            ForEach(viewModel.availableMetrics) { metric in
                let isSelected = metric == viewModel.effectiveMetric
                Button {
                    viewModel.metric = metric
                } label: {
                    Text(metric.title)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(isSelected ? Color.liftraOnPrimary : Color.primary)
                        .padding(.horizontal, Spacing.m)
                        .frame(minHeight: Layout.minTapTarget)
                        .background(isSelected ? Color.liftraInk : Color.liftraSurfaceSunken, in: Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(isSelected ? .isSelected : [])
            }
            Spacer()
            if viewModel.effectiveMetric == .estimatedOneRepMax {
                Button {
                    withAnimation(reduceMotion ? nil : .snappy) { showsExplanation.toggle() }
                } label: {
                    Image(systemName: "info.circle")
                        .frame(width: Layout.minTapTarget, height: Layout.minTapTarget)
                }
                .accessibilityLabel(Text("What is Est. 1RM?"))
            }
        }
    }

    @ViewBuilder
    private var headline: some View {
        if showsExplanation && viewModel.effectiveMetric == .estimatedOneRepMax {
            Text("An estimate of the most you could lift once, calculated from sets of 12 reps or fewer.")
                .font(.footnote)
                .foregroundStyle(Color.liftraSecondaryText)
                .padding(Spacing.m)
                .background(Color.liftraSurfaceSunken, in: RoundedRectangle(cornerRadius: Radius.control, style: .continuous))
        }
        let metric = viewModel.effectiveMetric
        if let latest = viewModel.chartValues.last {
            HStack(alignment: .firstTextBaseline, spacing: Spacing.m) {
                MetricText(value: metric.format(latest.value), unit: metric.unit, valueFont: .liftraNumber(.largeTitle, weight: .bold))
                if let change = viewModel.change {
                    Label {
                        Text(verbatim: changeText(change, metric: metric))
                    } icon: {
                        Image(systemName: change >= 0 ? "arrow.up.right" : "arrow.down.right")
                    }
                    .font(.subheadline.weight(.semibold).monospacedDigit())
                    .accessibilityLabel(Text("Change in this period: \(changeText(change, metric: metric))"))
                }
            }
        }
    }

    private func changeText(_ change: Double, metric: ProgressMetric) -> String {
        "\(change >= 0 ? "+" : "−")\(metric.format(abs(change))) \(metric.unit)"
    }

    private var chart: some View {
        let metric = viewModel.effectiveMetric
        let values = viewModel.chartValues
        let best = values.map(\.value).max()
        let selected = selectedDate.flatMap { date in
            values.min { abs($0.point.date.timeIntervalSince(date)) < abs($1.point.date.timeIntervalSince(date)) }
        }
        return Chart {
            ForEach(values, id: \.point.workoutID) { item in
                LineMark(x: .value("Date", item.point.date), y: .value(metric.unit, item.value))
                    .foregroundStyle(Color.liftraInk)
                    .interpolationMethod(.monotone)
                PointMark(x: .value("Date", item.point.date), y: .value(metric.unit, item.value))
                    .foregroundStyle(Color.liftraInk)
                    .symbolSize(item.value == best ? 120 : 30)
                    .accessibilityLabel(Text(item.point.date.formatted(.dateTime.month().day())))
                    .accessibilityValue(Text(verbatim: item.value == best
                        ? "\(metric.format(item.value)) \(metric.unit), \(String(localized: "Highest in this period"))"
                        : "\(metric.format(item.value)) \(metric.unit)"))
            }
            if let selected {
                RuleMark(x: .value("Date", selected.point.date))
                    .foregroundStyle(Color.liftraTertiary)
                    .annotation(position: .top, overflowResolution: .init(x: .fit, y: .disabled)) {
                        Text(verbatim: "\(selected.point.date.formatted(.dateTime.month().day()))  \(metric.format(selected.value)) \(metric.unit)")
                            .font(.caption.weight(.semibold).monospacedDigit())
                            .padding(.horizontal, Spacing.s)
                            .padding(.vertical, Spacing.xs)
                            .background(Color.liftraSurfaceSunken, in: Capsule())
                    }
                PointMark(x: .value("Date", selected.point.date), y: .value(metric.unit, selected.value))
                    .foregroundStyle(Color.liftraVoice)
                    .symbolSize(140)
            }
        }
        .chartYScale(domain: .automatic(includesZero: false))
        .chartXSelection(value: $selectedDate)
        .frame(height: 200)
    }

    @ViewBuilder
    private var footer: some View {
        if let days = viewModel.daysSinceLastRecord {
            Text(days == 0 ? "You set a personal record today." : "\(days) days since your last personal record")
                .font(.footnote)
                .foregroundStyle(Color.liftraSecondaryText)
        }
    }
}

private struct WeeklyCountSection: View {
    let weeks: [TrainingWeeks.Week]
    let goal: Int

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.m) {
            HStack(alignment: .firstTextBaseline) {
                SectionLabel(title: "Workouts per Week")
                Spacer()
                Text("Goal \(goal)")
                    .font(.caption)
                    .foregroundStyle(Color.liftraSecondaryText)
            }
            Chart {
                ForEach(weeks, id: \.start) { week in
                    BarMark(x: .value("Week", week.start, unit: .weekOfYear), y: .value("Workouts", week.count))
                        .foregroundStyle(Color.liftraInk)
                        .annotation(position: .top) {
                            if week.count >= goal {
                                Image(systemName: "checkmark")
                                    .font(.caption2.weight(.bold))
                                    .foregroundStyle(Color.liftraSecondaryText)
                                    .accessibilityLabel(Text("Goal reached"))
                            }
                        }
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
}

private struct MuscleGroupSection: View {
    let loads: [MuscleGroupLoad]
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.m) {
            HStack(alignment: .firstTextBaseline) {
                SectionLabel(title: "Sets per Week by Muscle")
                Spacer()
                Text("Primary muscle only")
                    .font(.caption)
                    .foregroundStyle(Color.liftraSecondaryText)
            }
            VStack(alignment: .leading, spacing: Spacing.s) {
                let maxValue = loads.map(\.setsPerWeek).max() ?? 1
                ForEach(loads) { load in
                    row(load, maxValue: maxValue)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(Text("\(load.group.displayName): \(load.setsPerWeek.formatted(.number.precision(.fractionLength(1)))) sets per week"))
                }
            }
            .liftraCard()
        }
    }

    @ViewBuilder
    private func row(_ load: MuscleGroupLoad, maxValue: Double) -> some View {
        let name = Text(load.group.displayName).font(.subheadline)
        let value = Text(load.setsPerWeek.formatted(.number.precision(.fractionLength(1))))
            .font(.subheadline.monospacedDigit())
        let bar = GeometryReader { proxy in
            Capsule()
                .fill(Color.liftraInk)
                .frame(width: max(6, proxy.size.width * load.setsPerWeek / maxValue))
        }
        .frame(height: 10)

        if dynamicTypeSize.isAccessibilitySize {
            VStack(alignment: .leading, spacing: Spacing.xs) {
                HStack {
                    name
                    Spacer()
                    value
                }
                bar
            }
        } else {
            HStack(spacing: Spacing.m) {
                name
                    .frame(width: 88, alignment: .leading)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                bar
                value.frame(width: 40, alignment: .trailing)
            }
        }
    }
}

private struct RecentRecordsSection: View {
    let records: [PersonalRecordEvent]

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.m) {
            SectionLabel(title: "Recent Personal Records")
            if records.isEmpty {
                Text("Beat a past best and it will show up here.")
                    .foregroundStyle(Color.liftraSecondaryText)
                    .liftraCard()
            } else {
                VStack(spacing: 0) {
                    ForEach(records.indices, id: \.self) { index in
                        let record = records[index]
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(record.exerciseName).font(.body.weight(.semibold))
                                Text(WorkoutFormat.shortDate(record.date))
                                    .font(.subheadline)
                                    .foregroundStyle(Color.liftraSecondaryText)
                            }
                            Spacer()
                            Text(valueText(record))
                                .font(.liftraNumber(.body))
                        }
                        .padding(.vertical, Spacing.s)
                        .accessibilityElement(children: .combine)
                        if index < records.count - 1 { Divider() }
                    }
                }
                .liftraCard()
            }
        }
    }

    private func valueText(_ record: PersonalRecordEvent) -> String {
        let reps = record.reps.map { "\($0)" } ?? "—"
        guard let weight = record.weightKg, weight > 0 else { return String(localized: "\(reps) reps") }
        return "\(WorkoutFormat.weight(weight)) kg × \(reps)"
    }
}
