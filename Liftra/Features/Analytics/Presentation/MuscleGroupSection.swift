import SwiftUI

/// 分析の部位別（Issue #79）。ホームの筋肉マップと同じ数え方の週平均で、胸・背中などは細かい部位に開ける。
struct MuscleGroupSection: View {
    let loads: [MuscleGroupLoad]
    @State private var expanded: Set<MuscleGroup> = []
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.m) {
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .firstTextBaseline) {
                    SectionLabel(title: "Sets per Week by Muscle")
                    Spacer()
                    weeklyAverageCaption
                }
                VStack(alignment: .leading, spacing: Spacing.xs) {
                    SectionLabel(title: "Sets per Week by Muscle")
                    weeklyAverageCaption
                }
            }
            VStack(alignment: .leading, spacing: 0) {
                let maxValue = loads.map(\.setsPerWeek).max() ?? 1
                ForEach(loads) { load in
                    groupRow(load, maxValue: maxValue)
                    if expanded.contains(load.group) {
                        ForEach(load.muscles, id: \.muscle) { muscle in
                            LoadRow(name: Text(muscle.muscle.displayName), value: muscle.setsPerWeek, maxValue: maxValue, isDetail: true)
                                .padding(.vertical, Spacing.xs)
                                .accessibilityElement(children: .ignore)
                                .accessibilityLabel(Text(muscle.muscle.displayName))
                                .accessibilityValue(Text("\(Self.format(muscle.setsPerWeek)) sets per week"))
                        }
                    }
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

    @ViewBuilder
    private func groupRow(_ load: MuscleGroupLoad, maxValue: Double) -> some View {
        let row = LoadRow(
            name: Text(load.group.displayName),
            value: load.setsPerWeek,
            maxValue: maxValue,
            isDetail: false,
            disclosure: load.muscles.isEmpty ? nil : expanded.contains(load.group)
        )
        .frame(minHeight: Layout.minTapTarget)
        if load.muscles.isEmpty {
            row
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(Text(load.group.displayName))
                .accessibilityValue(Text("\(Self.format(load.setsPerWeek)) sets per week"))
        } else {
            let isExpanded = expanded.contains(load.group)
            Button {
                withAnimation(reduceMotion ? nil : .snappy) {
                    if isExpanded { expanded.remove(load.group) } else { expanded.insert(load.group) }
                }
            } label: {
                row.contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(load.group.displayName))
            .accessibilityValue(Text("\(Self.format(load.setsPerWeek)) sets per week") + Text(verbatim: ", ") + (isExpanded ? Text("Expanded") : Text("Collapsed")))
            .accessibilityHint(isExpanded ? Text("Hides the muscles in this group") : Text("Shows the muscles in this group"))
        }
    }

    private var weeklyAverageCaption: some View {
        Text("Weekly average")
            .font(.caption)
            .foregroundStyle(Color.liftraSecondaryText)
    }

    static func format(_ sets: Double) -> String {
        sets.formatted(.number.precision(.fractionLength(1)))
    }
}

private struct LoadRow: View {
    let name: Text
    let value: Double
    let maxValue: Double
    let isDetail: Bool
    /// 開閉できる行なら開いているか。開閉できない行は nil。
    var disclosure: Bool?
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @ScaledMetric private var nameWidth: CGFloat = 88
    @ScaledMetric private var chevronWidth: CGFloat = 14

    var body: some View {
        let font: Font = isDetail ? .footnote : .subheadline
        let label = name.font(font).foregroundStyle(isDetail ? Color.liftraSecondaryText : Color.primary)
        let number = Text(MuscleGroupSection.format(value)).font(font.monospacedDigit())
        if dynamicTypeSize.isAccessibilitySize {
            VStack(alignment: .leading, spacing: Spacing.xs) {
                HStack {
                    label
                    Spacer()
                    number
                    chevron
                }
                bar
            }
            .padding(.leading, isDetail ? Spacing.l : 0)
        } else {
            HStack(spacing: Spacing.m) {
                label
                    .padding(.leading, isDetail ? Spacing.m : 0)
                    .frame(width: nameWidth, alignment: .leading)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                bar
                number.frame(minWidth: 36, alignment: .trailing)
                chevron
            }
        }
    }

    private var bar: some View {
        GeometryReader { proxy in
            Capsule()
                .fill(isDetail ? Color.liftraTertiary : Color.liftraInk)
                .frame(width: max(4, proxy.size.width * value / max(maxValue, 0.1)))
        }
        .frame(height: isDetail ? 6 : 10)
    }

    // 開ける行と開けない行で棒の右端がずれないよう、開けない行にも同じ幅を空けておく。
    private var chevron: some View {
        Image(systemName: disclosure == true ? "chevron.up" : "chevron.down")
            .font(.caption.weight(.semibold))
            .foregroundStyle(Color.liftraSecondaryText)
            .opacity(disclosure == nil ? 0 : 1)
            .frame(width: chevronWidth)
            .accessibilityHidden(true)
    }
}
