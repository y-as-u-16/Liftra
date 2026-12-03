import SwiftUI

/// 1面分の全身図。絵は Canvas で描き、その上に部位ごとの透明なボタンを重ねてタップを受ける。
/// 小さい部位は狙いにくく、VoiceOver の枠も部位の形に絞れないため、同じ選択は下の部位ボタンからもできるようにし、図は読み上げから外す。
struct MuscleBodyFigure: View {
    let side: BodySide
    let setsPerWeek: [MuscleGroup: Double]
    @Binding var selected: MuscleGroup?
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.muscleMapWeeklyTarget) private var target

    private static let dimmedOpacity = 0.45

    var body: some View {
        let figure = BodyMapFigure.of(side)
        ZStack {
            Canvas { context, size in
                draw(figure, in: &context, size: size)
            }
            ForEach(figure.layers) { layer in
                let shape = BodyMapShape(figure: figure, path: layer.path)
                Button {
                    selected = selected == layer.group ? nil : layer.group
                } label: {
                    Color.clear
                }
                .buttonStyle(.plain)
                .contentShape(shape)
            }
        }
        .aspectRatio(figure.bounds.width / figure.bounds.height, contentMode: .fit)
        .accessibilityHidden(true)
    }

    private func draw(_ figure: BodyMapFigure, in context: inout GraphicsContext, size: CGSize) {
        let transform = figure.transform(fitting: CGRect(origin: .zero, size: size))
        let lineScale: CGFloat = contrast == .increased ? 1.6 : 1
        var selectedOutline = Path()
        for part in figure.parts {
            let path = part.path.applying(transform)
            var layer = context
            if let group = part.group, let selected, group != selected {
                layer.opacity = Self.dimmedOpacity
            }
            let style = BodyPartStyle(part.group.map { .muscle(setsPerWeek: setsPerWeek[$0] ?? 0, target: target) } ?? .outline)
            layer.fill(path, with: .color(style.fill))
            if style.isShaded {
                // 左上を明るく右下を暗くして膨らみに見せる。段階の濃淡より目立たない強さに抑える。
                let box = path.boundingRect
                layer.fill(path, with: .linearGradient(
                    Gradient(colors: [.white.opacity(0.12), .white.opacity(0), .black.opacity(0.08)]),
                    startPoint: CGPoint(x: box.minX, y: box.minY),
                    endPoint: CGPoint(x: box.maxX, y: box.maxY)
                ))
            }
            layer.stroke(path, with: .color(style.stroke), lineWidth: style.lineWidth * lineScale)
            if part.group != nil, part.group == selected {
                selectedOutline.addPath(path)
            }
        }
        // 隣のパーツに隠れないよう、選択の輪郭は全部描いた後に重ねる。
        context.stroke(selectedOutline, with: .color(Color.liftraInk), lineWidth: 2 * lineScale)
    }
}

private struct BodyPartStyle {
    enum Kind {
        /// 頭・手など、アプリの部位に当たらないパーツ。
        case outline
        case muscle(setsPerWeek: Double, target: Int)
    }

    let fill: Color
    let stroke: Color
    let lineWidth: CGFloat
    let isShaded: Bool

    init(_ kind: Kind) {
        switch kind {
        case .outline:
            fill = Color.liftraSurfaceSunken
            stroke = Color.liftraHairline
            lineWidth = 0.75
            isShaded = false
        case .muscle(let sets, let target) where MuscleVolumeLevel(setsPerWeek: sets, target: target) == .untrained:
            // 塗らずに輪郭だけ出す。濃さだけに頼らず「やっていない」と分かるように。
            fill = Color.liftraSurface
            stroke = Color.liftraTertiary
            lineWidth = 1
            isShaded = false
        case .muscle(let sets, let target):
            fill = Self.muscleColor(progress: MuscleVolumeLevel.progress(setsPerWeek: sets, target: target))
            // 一番薄い塗りでも背景と見分けられるよう、輪郭は中間の灰色にする。
            stroke = Color.liftraTertiary
            lineWidth = 0.75
            isShaded = true
        }
    }

    /// 多くやった部位ほど濃い赤にする。黒の濃淡だと灰色ばかりで差が見えにくく、朱は「いまのこと」に取ってあるため別の赤を使う。
    /// 少しでもやった部位が未実施と見分けられるよう、薄い側の下限を設ける。
    static func muscleColor(progress: Double) -> Color {
        Color.liftraMuscle.opacity(minimumOpacity + (1 - minimumOpacity) * progress)
    }

    private static let minimumOpacity = 0.15
}

extension MuscleVolumeLevel {
    var title: LocalizedStringResource {
        switch self {
        case .untrained: "Not trained"
        case .low: "Low"
        case .moderate: "Getting there"
        case .enough: "On target"
        }
    }
}

extension EnvironmentValues {
    /// 図・部位ボタン・凡例が同じ目安で塗るよう、マップ全体に配る。
    @Entry var muscleMapWeeklyTarget: Int = MuscleVolumeLevel.defaultWeeklyTargetSets
}

extension MuscleMapPeriod {
    var title: LocalizedStringResource {
        switch self {
        case .oneWeek: "1W"
        case .oneMonth: "1M"
        case .threeMonths: "3M"
        case .oneYear: "1Y"
        }
    }

    var accessibilityTitle: LocalizedStringResource {
        switch self {
        case .oneWeek: "Last week"
        case .oneMonth: "Last month"
        case .threeMonths: "Last 3 months"
        case .oneYear: "Last year"
        }
    }
}

/// ホームの筋肉マップ（Issue #33）。期間と目安はこの場で変える。この図にしか効かない設定なので、設定画面には置かない。
struct MuscleMapSection: View {
    let summary: MuscleMapSummary
    let onPeriodChange: (MuscleMapPeriod) -> Void
    let onTargetChange: (Int) -> Void
    @State private var selected: MuscleGroup?
    @State private var isShowingLicense = false
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @ScaledMetric private var legendBarWidth: CGFloat = 72
    @ScaledMetric private var legendBarHeight: CGFloat = 10

    private static let figureMaxHeight: CGFloat = 340

    private var setsPerWeek: [MuscleGroup: Double] { summary.setsPerWeek }
    private var target: Int { summary.weeklySetTarget }

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.m) {
            ViewThatFits(in: .horizontal) {
                HStack {
                    SectionLabel(title: "Muscle Map")
                    Spacer()
                    targetMenu
                }
                VStack(alignment: .leading, spacing: Spacing.xs) {
                    SectionLabel(title: "Muscle Map")
                    targetMenu
                }
            }
            VStack(alignment: .leading, spacing: Spacing.m) {
                periodPicker
                VStack(alignment: .leading, spacing: Spacing.xs) {
                    progressHeadline
                    Text("Weekly average over the selected period. Primary muscle only.")
                        .font(.caption)
                        .foregroundStyle(Color.liftraSecondaryText)
                }
                figures
                detail
                legend
                muscleButtons
            }
            .liftraCard()
            Button("Illustration license") { isShowingLicense = true }
                .font(.caption)
                .foregroundStyle(Color.liftraSecondaryText)
                .frame(maxWidth: .infinity, minHeight: Layout.minTapTarget, alignment: .trailing)
                .contentShape(Rectangle())
        }
        .environment(\.muscleMapWeeklyTarget, target)
        .sheet(isPresented: $isShowingLicense) {
            BodyMapLicenseSheet()
        }
    }

    /// 頑張る量は人それぞれなので、色の濃さの基準になる目安を選べるようにする。
    private var targetMenu: some View {
        Menu {
            Picker("Weekly Sets Target", selection: Binding(get: { target }, set: onTargetChange)) {
                ForEach(Array(MuscleVolumeLevel.weeklyTargetRange), id: \.self) { sets in
                    Text("\(sets) sets a week").tag(sets)
                }
            }
        } label: {
            // 隣の「今週の目標」（回数）と別物だと分かるよう、アイコンを変える。開閉の印で押せることを示す。
            HStack(spacing: Spacing.xs) {
                Label("Target: \(target) sets a week", systemImage: "slider.horizontal.3")
                Image(systemName: "chevron.up.chevron.down")
                    .font(.caption.weight(.semibold))
                    .accessibilityHidden(true)
            }
            .font(.subheadline.weight(.semibold))
            .frame(minHeight: Layout.minTapTarget)
        }
        .accessibilityHint(Text("Changes how many sets per muscle each week count as on target."))
    }

    private var periodPicker: some View {
        Picker("Period", selection: Binding(get: { summary.period }, set: onPeriodChange)) {
            ForEach(MuscleMapPeriod.allCases, id: \.self) { period in
                Text(period.title)
                    .accessibilityLabel(Text(period.accessibilityTitle))
                    .tag(period)
            }
        }
        .pickerStyle(.segmented)
    }

    private var progressHeadline: some View {
        HStack(alignment: .firstTextBaseline, spacing: Spacing.s) {
            Text("\(summary.onTargetCount) / \(MuscleGroup.trainable.count)")
                .font(.liftraNumber(.largeTitle, weight: .bold))
            Text("muscles on target")
                .foregroundStyle(Color.liftraSecondaryText)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("\(summary.onTargetCount) of \(MuscleGroup.trainable.count) muscles on target"))
    }

    private var figures: some View {
        HStack(alignment: .top, spacing: Spacing.m) {
            ForEach(BodySide.allCases, id: \.self) { side in
                VStack(spacing: Spacing.xs) {
                    MuscleBodyFigure(side: side, setsPerWeek: setsPerWeek, selected: $selected)
                        .frame(maxHeight: Self.figureMaxHeight)
                    Text(side.title)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(Color.liftraSecondaryText)
                        .accessibilityHidden(true)
                }
                .frame(maxWidth: .infinity)
            }
        }
    }

    private var summaryText: Text {
        let lacking = MuscleVolumeLevel.lacking(in: setsPerWeek, target: target)
        guard !lacking.isEmpty else { return Text("Every muscle is on target.") }
        let names = lacking.map { String(localized: $0.displayName) }.formatted(.list(type: .and))
        return Text("Below \(target) sets a week: \(names)")
    }

    @ViewBuilder
    private var detail: some View {
        if let selected {
            let sets = setsPerWeek[selected] ?? 0
            Text("\(Text(selected.displayName).bold()): \(sets.formatted(.number.precision(.fractionLength(1)))) sets a week (target \(target))")
                .font(.subheadline.monospacedDigit())
                .frame(maxWidth: .infinity, alignment: .leading)
        } else {
            VStack(alignment: .leading, spacing: Spacing.xs) {
                summaryText
                    .font(.subheadline)
                Text("Tap a muscle to see its sets.")
                    .font(.caption)
                    .foregroundStyle(Color.liftraSecondaryText)
                    .accessibilityHidden(true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var legend: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: Spacing.m) { legendItems }
            VStack(alignment: .leading, spacing: Spacing.xs) { legendItems }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityHidden(true)
    }

    @ViewBuilder
    private var legendItems: some View {
        HStack(spacing: Spacing.xs) {
            LevelSwatch(setsPerWeek: 0)
            legendText(MuscleVolumeLevel.untrained.title)
        }
        HStack(spacing: Spacing.xs) {
            legendText(MuscleVolumeLevel.low.title)
            Capsule()
                .fill(LinearGradient(
                    colors: [BodyPartStyle.muscleColor(progress: 0), BodyPartStyle.muscleColor(progress: 1)],
                    startPoint: .leading,
                    endPoint: .trailing
                ))
                .overlay { Capsule().stroke(Color.liftraTertiary, lineWidth: 0.75) }
                .frame(width: legendBarWidth, height: legendBarHeight)
            legendText(MuscleVolumeLevel.enough.title)
        }
    }

    private func legendText(_ title: LocalizedStringResource) -> some View {
        Text(title)
            .font(.caption)
            .foregroundStyle(Color.liftraSecondaryText)
            .fixedSize()
    }

    private var muscleButtons: some View {
        let columns = Array(
            repeating: GridItem(.flexible(), spacing: Spacing.s),
            count: dynamicTypeSize.isAccessibilitySize ? 1 : 2
        )
        return LazyVGrid(columns: columns, spacing: Spacing.s) {
            ForEach(MuscleGroup.trainable, id: \.self) { group in
                MuscleButton(group: group, setsPerWeek: setsPerWeek[group] ?? 0, isSelected: selected == group) {
                    selected = selected == group ? nil : group
                }
            }
        }
    }
}

private struct LevelSwatch: View {
    let setsPerWeek: Double
    @ScaledMetric private var size: CGFloat = 10
    @Environment(\.muscleMapWeeklyTarget) private var target

    var body: some View {
        let style = BodyPartStyle(.muscle(setsPerWeek: setsPerWeek, target: target))
        Circle()
            .fill(style.fill)
            .overlay { Circle().stroke(style.stroke, lineWidth: 1) }
            .frame(width: size, height: size)
    }
}

/// 図の部位と同じ選択を、44pt 以上の大きさで行えるボタン。
private struct MuscleButton: View {
    let group: MuscleGroup
    let setsPerWeek: Double
    let isSelected: Bool
    let action: () -> Void

    @Environment(\.muscleMapWeeklyTarget) private var target
    private var level: MuscleVolumeLevel { MuscleVolumeLevel(setsPerWeek: setsPerWeek, target: target) }
    private var formattedSets: String { setsPerWeek.formatted(.number.precision(.fractionLength(1))) }

    var body: some View {
        Button(action: action) {
            HStack(spacing: Spacing.s) {
                LevelSwatch(setsPerWeek: setsPerWeek)
                Text(group.displayName)
                    .font(.subheadline)
                    .foregroundStyle(Color.liftraInk)
                Spacer(minLength: Spacing.xs)
                Text(formattedSets)
                    .font(.subheadline.monospacedDigit())
                    .foregroundStyle(Color.liftraSecondaryText)
            }
            .padding(.horizontal, Spacing.s)
            .frame(maxWidth: .infinity, minHeight: Layout.minTapTarget)
            .background {
                RoundedRectangle(cornerRadius: Radius.control, style: .continuous)
                    .fill(isSelected ? Color.liftraSurfaceSunken : Color.clear)
            }
            .overlay {
                RoundedRectangle(cornerRadius: Radius.control, style: .continuous)
                    .stroke(isSelected ? Color.liftraInk : Color.liftraHairline, lineWidth: isSelected ? 1.5 : 1)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(group.displayName))
        .accessibilityValue(valueText)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private var valueText: Text {
        guard level != .untrained else { return Text(level.title) }
        return Text("\(formattedSets) sets a week, \(Text(level.title))")
    }
}

private struct BodyMapLicenseSheet: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: Spacing.m) {
                    if let url = BodyMapLicense.url {
                        Link(BodyMapLicense.source, destination: url)
                            .font(.subheadline.weight(.semibold))
                    }
                    Text(verbatim: BodyMapLicense.text)
                        .font(.footnote.monospaced())
                        .textSelection(.enabled)
                }
                .padding()
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .navigationTitle(Text("Illustration license"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }
}
