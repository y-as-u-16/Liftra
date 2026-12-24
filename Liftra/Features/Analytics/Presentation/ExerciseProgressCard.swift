import Charts
import SwiftUI

/// 種目ページの成長グラフ（Issue #79, #84）。点を選ぶと、その日の記録へ移れる。
struct ExerciseProgressCard: View {
    @Bindable var viewModel: ExerciseAnalyticsViewModel
    @State private var selectedDate: Date?
    @State private var tappedPointID: UUID?
    @State private var showsExplanation = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    // 選んだ点の日付と元のセット（2行）を枠の上に出すための余白。文字を大きくしたら一緒に広げる。
    @ScaledMetric(relativeTo: .caption) private var selectionHeadroom: CGFloat = 32

    private typealias ChartValue = (point: ExerciseProgressPoint, value: Double)

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.m) {
            metricChips
            explanation
            headline
            if viewModel.chartValues.isEmpty {
                Text("No workouts in this period. Pick a longer period to see more.")
                    .font(.subheadline)
                    .foregroundStyle(Color.liftraSecondaryText)
                    .frame(maxWidth: .infinity, minHeight: 120)
            } else {
                chart
                selectedWorkoutLink
            }
        }
        .liftraCard()
    }

    private var metricChips: some View {
        HStack(alignment: .top, spacing: Spacing.s) {
            // 大きな文字では横に並べると切れるので縦に積む。
            ViewThatFits(in: .horizontal) {
                HStack(spacing: Spacing.s) { chipButtons }
                VStack(alignment: .leading, spacing: Spacing.s) { chipButtons }
            }
            Spacer()
            infoButton
        }
    }

    private var chipButtons: some View {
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
    }

    @ViewBuilder
    private var infoButton: some View {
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

    @ViewBuilder
    private var explanation: some View {
        if showsExplanation && viewModel.effectiveMetric == .estimatedOneRepMax {
            Text("An estimate of the most you could lift once, calculated from sets of 12 reps or fewer.")
                .font(.footnote)
                .foregroundStyle(Color.liftraSecondaryText)
                .padding(Spacing.m)
                .background(Color.liftraSurfaceSunken, in: RoundedRectangle(cornerRadius: Radius.control, style: .continuous))
        }
    }

    @ViewBuilder
    private var headline: some View {
        let metric = viewModel.effectiveMetric
        if let latest = viewModel.chartValues.last {
            VStack(alignment: .leading, spacing: Spacing.xs) {
                MetricText(value: metric.format(latest.value), unit: metric.unit, valueFont: .liftraNumber(.largeTitle, weight: .bold))
                if let change = viewModel.change {
                    ChangeLabel(change: change, metric: metric, comparison: "since the first workout in this period")
                }
            }
        }
    }

    private func nearest(to date: Date, in values: [ChartValue]) -> ChartValue? {
        values.min { abs($0.point.date.timeIntervalSince(date)) < abs($1.point.date.timeIntervalSince(date)) }
    }

    private var selected: ChartValue? {
        let values = viewModel.chartValues
        return selectedDate.flatMap { nearest(to: $0, in: values) }
            ?? tappedPointID.flatMap { id in values.first { $0.point.workoutID == id } }
    }

    private func pointValueText(_ item: ChartValue, metric: ProgressMetric) -> String {
        let value = "\(metric.format(item.value)) \(metric.unit)"
        return metric.sourceText(of: item.point).map { "\(value) (\($0))" } ?? value
    }

    // 線は記録した点どうしを直線で結ぶ。曲線にすると点の間に実在しない山や谷ができ、点の高さを読み違えやすかった（Issue #79）。
    private var chart: some View {
        let metric = viewModel.effectiveMetric
        let values = viewModel.chartValues
        let best = metric.best(of: values.map(\.value))
        let bestLabel = metric.lowerIsBetter ? String(localized: "Lowest in this period") : String(localized: "Highest in this period")
        let axis = ProgressChartScale.axis(for: values.map(\.value))
        let selected = selected
        return Chart {
            ForEach(values, id: \.point.workoutID) { item in
                LineMark(x: .value("Date", item.point.date), y: .value(metric.unit, item.value))
                    .foregroundStyle(Color.liftraInk)
                    .interpolationMethod(.linear)
                PointMark(x: .value("Date", item.point.date), y: .value(metric.unit, item.value))
                    .foregroundStyle(Color.liftraInk)
                    .symbolSize(item.value == best ? 120 : 30)
                    .accessibilityLabel(Text(item.point.date.formatted(.dateTime.month().day())))
                    .accessibilityValue(Text(verbatim: item.value == best
                        ? "\(pointValueText(item, metric: metric)), \(bestLabel)"
                        : pointValueText(item, metric: metric)))
            }
            if let selected {
                RuleMark(x: .value("Date", selected.point.date))
                    .foregroundStyle(Color.liftraTertiary)
                    .annotation(position: .top, overflowResolution: .init(x: .fit, y: .disabled)) {
                        selectionLabel(selected, metric: metric)
                    }
                PointMark(x: .value("Date", selected.point.date), y: .value(metric.unit, selected.value))
                    .foregroundStyle(Color.liftraVoice)
                    .symbolSize(140)
            }
        }
        .chartYScale(domain: axis?.domain ?? 0...1)
        .chartYAxis {
            AxisMarks(values: axis?.ticks ?? []) { value in
                AxisGridLine()
                AxisValueLabel {
                    if let tick = value.as(Double.self) {
                        Text(verbatim: tick.formatted(.number.precision(.fractionLength(0...1))))
                    }
                }
            }
        }
        .chartXSelection(value: $selectedDate)
        .chartOverlay { proxy in
            GeometryReader { geometry in
                Rectangle()
                    .fill(.clear)
                    .contentShape(Rectangle())
                    .onTapGesture { location in
                        selectTapped(at: location, proxy: proxy, geometry: geometry, values: values)
                    }
            }
        }
        .padding(.top, selectionHeadroom)
        .frame(height: 200 + selectionHeadroom)
    }

    /// 点をタップすると日付と値と元のセットを出し続ける。同じ点をもう一度タップすると閉じる。
    private func selectTapped(at location: CGPoint, proxy: ChartProxy, geometry: GeometryProxy, values: [ChartValue]) {
        guard let plotFrame = proxy.plotFrame,
              let date: Date = proxy.value(atX: location.x - geometry[plotFrame].origin.x),
              let item = nearest(to: date, in: values) else { return }
        tappedPointID = tappedPointID == item.point.workoutID ? nil : item.point.workoutID
    }

    private func selectionLabel(_ item: ChartValue, metric: ProgressMetric) -> some View {
        VStack(spacing: 0) {
            Text(verbatim: "\(item.point.date.formatted(.dateTime.month().day()))  \(metric.format(item.value)) \(metric.unit)")
                .font(.caption.weight(.semibold).monospacedDigit())
            if let source = metric.sourceText(of: item.point) {
                Text(verbatim: source)
                    .font(.caption2.monospacedDigit())
                    .foregroundStyle(Color.liftraSecondaryText)
            }
        }
        .padding(.horizontal, Spacing.s)
        .padding(.vertical, Spacing.xs)
        .background(Color.liftraSurfaceSunken, in: RoundedRectangle(cornerRadius: Radius.control, style: .continuous))
    }

    /// VoiceOver ではグラフの点を押せないので、最後の点を既定にして必ず記録へ移れるようにする。
    @ViewBuilder
    private var selectedWorkoutLink: some View {
        if let point = (selected ?? viewModel.chartValues.last)?.point {
            NavigationLink(value: AnalyticsRoute.workout(point.workoutID)) {
                HStack(spacing: Spacing.xs) {
                    Text("View workout on \(WorkoutFormat.shortDate(point.date))")
                    Image(systemName: "chevron.right").font(.caption.weight(.semibold))
                }
                .font(.subheadline.weight(.semibold))
                .frame(maxWidth: .infinity, minHeight: Layout.minTapTarget, alignment: .leading)
            }
        }
    }
}
