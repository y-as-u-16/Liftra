import SwiftUI

/// 1面分の全身図。絵は Canvas で描き、その上に部位ごとの透明なボタンを重ねてタップと VoiceOver を受ける。
struct MuscleBodyFigure: View {
    let side: BodySide
    let setsPerWeek: [MuscleGroup: Double]
    @Binding var selected: MuscleGroup?

    private static let dimmedOpacity = 0.3

    var body: some View {
        let figure = BodyMapFigure.of(side)
        let readable = BodyMapFigure.firstAppearingGroups(on: side)
        ZStack {
            Canvas { context, size in
                draw(figure, in: &context, size: size)
            }
            .accessibilityHidden(true)
            ForEach(figure.layers) { layer in
                hitTarget(layer, figure: figure, isReadable: readable.contains(layer.group))
            }
        }
        .aspectRatio(figure.bounds.width / figure.bounds.height, contentMode: .fit)
    }

    private func draw(_ figure: BodyMapFigure, in context: inout GraphicsContext, size: CGSize) {
        let transform = figure.transform(fitting: CGRect(origin: .zero, size: size))
        for part in figure.parts {
            let path = part.path.applying(transform)
            var layer = context
            if let group = part.group, let selected, group != selected {
                layer.opacity = Self.dimmedOpacity
            }
            let style = BodyPartStyle(level: part.group.map(level(of:)))
            layer.fill(path, with: .color(style.fill))
            if part.group != nil {
                // パーツごとに左上を明るく右下を暗くして、筋肉の膨らみに見せる。
                let box = path.boundingRect
                layer.fill(path, with: .linearGradient(
                    Gradient(colors: [.white.opacity(0.28), .white.opacity(0), .black.opacity(0.14)]),
                    startPoint: CGPoint(x: box.minX, y: box.minY),
                    endPoint: CGPoint(x: box.maxX, y: box.maxY)
                ))
            }
            layer.stroke(path, with: .color(style.stroke), lineWidth: style.lineWidth)
            if part.group != nil, part.group == selected {
                layer.stroke(path, with: .color(Color.liftraInk), lineWidth: 1.5)
            }
        }
    }

    private func hitTarget(_ layer: BodyMapFigure.Layer, figure: BodyMapFigure, isReadable: Bool) -> some View {
        let shape = BodyMapShape(figure: figure, path: layer.path)
        let group = layer.group
        return Button {
            selected = selected == group ? nil : group
        } label: {
            Color.clear.contentShape(shape)
        }
        .buttonStyle(.plain)
        .contentShape(shape)
        .accessibilityLabel(Text(group.displayName))
        .accessibilityValue(Text("\(formattedSets(group)) sets a week, \(Text(level(of: group).title))"))
        .accessibilityAddTraits(selected == group ? .isSelected : [])
        .accessibilityHidden(!isReadable)
    }

    private func level(of group: MuscleGroup) -> MuscleVolumeLevel {
        MuscleVolumeLevel(setsPerWeek: setsPerWeek[group] ?? 0)
    }

    private func formattedSets(_ group: MuscleGroup) -> String {
        (setsPerWeek[group] ?? 0).formatted(.number.precision(.fractionLength(1)))
    }
}

/// 全身図のパーツの塗りと線。部位を持たないパーツは `level` が nil。
private struct BodyPartStyle {
    let fill: Color
    let stroke: Color
    let lineWidth: CGFloat

    init(level: MuscleVolumeLevel?) {
        switch level {
        case nil:
            fill = Color.liftraSurfaceSunken
            stroke = Color.liftraHairline
            lineWidth = 0.75
        case .none?:
            // 塗らずに輪郭だけ出す。色の濃さだけに頼らず「やっていない」と分かるように。
            fill = Color.liftraSurface
            stroke = Color.liftraTertiary
            lineWidth = 1
        case let level?:
            fill = level.color
            stroke = Color.liftraSurface
            lineWidth = 0.75
        }
    }
}

extension MuscleVolumeLevel {
    /// 黒＝やったこと（DesignTokens）に合わせ、やった量を黒の濃さで表す。
    var color: Color {
        switch self {
        case .none: Color.liftraSurface
        case .low: Color.liftraInk.opacity(0.25)
        case .moderate: Color.liftraInk.opacity(0.55)
        case .enough: Color.liftraInk
        }
    }

    var title: LocalizedStringResource {
        switch self {
        case .none: "Not trained"
        case .low: "Low"
        case .moderate: "Getting there"
        case .enough: "On target"
        }
    }
}

/// 分析画面の全身図。前面と背面を並べ、叩いた部位の数字を下に出す。
struct MuscleMapSection: View {
    let setsPerWeek: [MuscleGroup: Double]
    @State private var selected: MuscleGroup?
    @State private var isShowingLicense = false

    private static let figureMaxHeight: CGFloat = 340

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.m) {
            HStack(alignment: .firstTextBaseline) {
                SectionLabel(title: "Muscle Map")
                Spacer()
                Text("Primary muscle only")
                    .font(.caption)
                    .foregroundStyle(Color.liftraSecondaryText)
            }
            VStack(alignment: .leading, spacing: Spacing.m) {
                HStack(alignment: .top, spacing: Spacing.m) {
                    ForEach(BodySide.allCases, id: \.self) { side in
                        VStack(spacing: Spacing.xs) {
                            MuscleBodyFigure(side: side, setsPerWeek: setsPerWeek, selected: $selected)
                                .frame(maxHeight: Self.figureMaxHeight)
                            Text(side.title)
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(Color.liftraSecondaryText)
                        }
                        .frame(maxWidth: .infinity)
                    }
                }
                .accessibilityElement(children: .contain)
                .accessibilityLabel(Text("Body chart"))
                detail
                legend
                Text("Weekly average over the selected period.")
                    .font(.caption)
                    .foregroundStyle(Color.liftraSecondaryText)
            }
            .liftraCard()
            Button("Illustration license") { isShowingLicense = true }
                .font(.caption)
                .foregroundStyle(Color.liftraSecondaryText)
                .frame(maxWidth: .infinity, alignment: .trailing)
        }
        .sheet(isPresented: $isShowingLicense) {
            BodyMapLicenseSheet()
        }
    }

    private var summaryText: Text {
        let lacking = MuscleVolumeLevel.lacking(in: setsPerWeek)
        guard !lacking.isEmpty else { return Text("Every muscle is on target.") }
        let names = lacking.map { String(localized: $0.displayName) }.formatted(.list(type: .and))
        return Text("Below \(Int(MuscleVolumeLevel.weeklyTargetSets)) sets a week: \(names)")
    }

    @ViewBuilder
    private var detail: some View {
        if let selected {
            let sets = setsPerWeek[selected] ?? 0
            Text("\(Text(selected.displayName).bold()): \(sets.formatted(.number.precision(.fractionLength(1)))) sets a week (target \(Int(MuscleVolumeLevel.weeklyTargetSets)))")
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

    private var legendItems: some View {
        ForEach(MuscleVolumeLevel.allCases, id: \.self) { level in
            HStack(spacing: Spacing.xs) {
                let style = BodyPartStyle(level: level)
                Circle()
                    .fill(style.fill)
                    .overlay { Circle().stroke(style.stroke, lineWidth: 1) }
                    .frame(width: 10, height: 10)
                Text(level.title)
                    .font(.caption)
                    .foregroundStyle(Color.liftraSecondaryText)
                    .fixedSize()
            }
        }
    }
}

/// 筋肉図の元データのライセンス全文。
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
