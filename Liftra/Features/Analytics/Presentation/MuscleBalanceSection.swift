import Charts
import SwiftUI

/// 部位のバランス（Issue #84）。ホームの筋肉マップと同じ19部位・同じ目安・同じ4段階の色で、足りない部位を先に見せる。
struct MuscleBalanceSection: View {
    let rows: [MuscleBalanceRow]
    let target: Int
    let onSelect: (Muscle) -> Void
    @State private var showsAll = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let onTargetCount = MuscleBalance.onTargetCount(in: rows)
        let shown = showsAll ? rows : Array(rows.prefix(Self.collapsedCount))
        VStack(alignment: .leading, spacing: Spacing.m) {
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .firstTextBaseline) {
                    SectionLabel(title: "Muscle Balance")
                    Spacer()
                    caption
                }
                VStack(alignment: .leading, spacing: Spacing.xs) {
                    SectionLabel(title: "Muscle Balance")
                    caption
                }
            }
            VStack(alignment: .leading, spacing: 0) {
                Text("\(onTargetCount) of \(rows.count) muscles on target")
                    .font(.subheadline.weight(.semibold))
                    .padding(.bottom, Spacing.s)
                let maxValue = max(rows.map(\.setsPerWeek).max() ?? 0, Double(target))
                ForEach(shown, id: \.muscle) { row in
                    MuscleBalanceRowView(row: row, target: target, maxValue: maxValue) { onSelect(row.muscle) }
                }
                if rows.count > Self.collapsedCount {
                    Button {
                        withAnimation(reduceMotion ? nil : .snappy) { showsAll.toggle() }
                    } label: {
                        HStack {
                            Text(showsAll ? "Show fewer" : "Show all \(rows.count) muscles")
                            Spacer()
                            Image(systemName: showsAll ? "chevron.up" : "chevron.down")
                                .font(.caption.weight(.semibold))
                                .accessibilityHidden(true)
                        }
                        .font(.subheadline.weight(.semibold))
                        .frame(minHeight: Layout.minTapTarget)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
                Divider()
                    .padding(.vertical, Spacing.s)
                Text("Each set counts toward every muscle it works — Major as 1, Moderate as 0.6, Minor as 0.3 — so these add up to more than your total sets.")
                    .font(.footnote)
                    .foregroundStyle(Color.liftraSecondaryText)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .liftraCard()
        }
    }

    /// 足りない部位から並べ、まずは手を打つべき数部位だけを見せる。
    private static let collapsedCount = 6

    private var caption: some View {
        Text("Weekly average · target \(target) sets")
            .font(.caption)
            .foregroundStyle(Color.liftraSecondaryText)
    }
}

private struct MuscleBalanceRowView: View {
    let row: MuscleBalanceRow
    let target: Int
    let maxValue: Double
    let onTap: () -> Void
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @ScaledMetric private var nameWidth: CGFloat = 96

    var body: some View {
        Button(action: onTap) {
            Group {
                if dynamicTypeSize.isAccessibilitySize {
                    VStack(alignment: .leading, spacing: Spacing.xs) {
                        HStack {
                            name
                            Spacer()
                            number
                        }
                        bar
                    }
                } else {
                    HStack(spacing: Spacing.m) {
                        name
                            .frame(width: nameWidth, alignment: .leading)
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                        bar
                        number.frame(minWidth: 36, alignment: .trailing)
                    }
                }
            }
            .frame(minHeight: Layout.minTapTarget)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(row.muscle.displayName))
        .accessibilityValue(Text("\(row.setsText) sets per week") + Text(verbatim: ", ") + Text(row.level.title))
        .accessibilityHint(Text("Shows weekly sets over time"))
    }

    private var name: some View {
        Text(row.muscle.displayName)
            .font(.subheadline)
            .foregroundStyle(row.level == .untrained ? Color.liftraSecondaryText : Color.primary)
    }

    private var number: some View {
        Text(verbatim: row.setsText).font(.subheadline.monospacedDigit())
    }

    // 目安の位置に縦線を引き、棒がそこまで届いたかで足りなさを見せる。色はホームの筋肉マップと同じ段階。
    private var bar: some View {
        GeometryReader { proxy in
            let scale = proxy.size.width / max(maxValue, 0.1)
            ZStack(alignment: .leading) {
                Capsule().fill(Color.liftraSurfaceSunken)
                Capsule()
                    .fill(row.level.fill)
                    .overlay(Capsule().stroke(Color.liftraTertiary, lineWidth: row.level == .enough ? 0 : 0.5))
                    .frame(width: max(row.setsPerWeek > 0 ? 4 : 0, row.setsPerWeek * scale))
                Rectangle()
                    .fill(Color.liftraInk)
                    .frame(width: 1.5, height: 14)
                    .offset(x: Double(target) * scale - 0.75)
            }
            .frame(height: 10)
            .frame(maxHeight: .infinity)
        }
        .frame(height: 14)
    }
}

/// 1部位の週ごとのセット数（Issue #81）。
struct MuscleTrendSheet: View {
    let muscle: Muscle
    let weeks: [MuscleTrend.Week]
    let target: Int
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: Spacing.m) {
                Text("Sets per week, counted the same way as the muscle balance.")
                    .font(.footnote)
                    .foregroundStyle(Color.liftraSecondaryText)
                Chart {
                    ForEach(weeks, id: \.start) { week in
                        BarMark(x: .value("Week", week.start, unit: .weekOfYear), y: .value("Sets", week.sets))
                            .foregroundStyle(MuscleVolumeLevel(setsPerWeek: week.sets, target: target).fill)
                            .accessibilityLabel(Text(week.start.formatted(.dateTime.month().day())))
                            .accessibilityValue(Text("\(week.sets.formatted(.number.precision(.fractionLength(1)))) sets"))
                    }
                    RuleMark(y: .value("Target", target))
                        .foregroundStyle(Color.liftraInk)
                        .lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 4]))
                        .annotation(position: .top, alignment: .leading) {
                            Text("Target \(target)")
                                .font(.caption2)
                                .foregroundStyle(Color.liftraSecondaryText)
                        }
                }
                .chartYAxis { AxisMarks(values: .automatic(desiredCount: 4)) }
                .frame(height: 220)
                Spacer()
            }
            .padding(Spacing.l)
            .navigationTitle(Text(muscle.displayName))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
        .presentationDetents([.medium, .large])
    }
}
