import SwiftUI

/// 全身図の前面と背面。
enum BodySide: CaseIterable {
    case front
    case back

    var title: LocalizedStringResource {
        switch self {
        case .front: "Front View"
        case .back: "Back View"
        }
    }
}

/// 全身図の1パーツ。座標は幅 120・高さ 250 の枠の中で決め、表示の大きさに合わせて伸縮する。
/// 部位を持たないパーツ（頭・前腕など）は、体の輪郭として淡く塗る。
struct BodyRegion: Identifiable {
    enum Kind {
        case ellipse
        case capsule
        case rounded(CGFloat)
    }

    let id: String
    let group: MuscleGroup?
    let kind: Kind
    let rect: CGRect
    var rotation: Angle = .zero

    static let canvas = CGSize(width: 120, height: 250)

    static func regions(for side: BodySide) -> [BodyRegion] {
        common + (side == .front ? front : back)
    }

    /// 左右対称のパーツを、中心線 x=60 で折り返して2つ作る。
    private static func pair(
        _ id: String,
        _ group: MuscleGroup?,
        _ kind: Kind,
        _ rect: CGRect,
        rotation: Angle = .zero
    ) -> [BodyRegion] {
        let mirrored = CGRect(x: canvas.width - rect.maxX, y: rect.minY, width: rect.width, height: rect.height)
        return [
            BodyRegion(id: "\(id).left", group: group, kind: kind, rect: rect, rotation: rotation),
            BodyRegion(id: "\(id).right", group: group, kind: kind, rect: mirrored, rotation: -rotation),
        ]
    }

    private static let common: [BodyRegion] = [
        BodyRegion(id: "head", group: nil, kind: .ellipse, rect: CGRect(x: 48, y: 2, width: 24, height: 29)),
        BodyRegion(id: "neck", group: nil, kind: .rounded(4), rect: CGRect(x: 53, y: 28, width: 14, height: 12)),
        BodyRegion(id: "pelvis", group: nil, kind: .rounded(8), rect: CGRect(x: 41, y: 108, width: 38, height: 22)),
    ]
        + pair("forearm", nil, .capsule, CGRect(x: 17, y: 96, width: 12, height: 40), rotation: .degrees(8))
        + pair("hand", nil, .ellipse, CGRect(x: 13, y: 136, width: 11, height: 15))
        + pair("foot", nil, .ellipse, CGRect(x: 41, y: 236, width: 16, height: 10))

    private static let front: [BodyRegion] = pair("shoulder", .shoulders, .ellipse, CGRect(x: 28, y: 38, width: 22, height: 20))
        + pair("chest", .chest, .rounded(9), CGRect(x: 38, y: 43, width: 22, height: 24))
        + [BodyRegion(id: "abs", group: .core, kind: .rounded(9), rect: CGRect(x: 45, y: 68, width: 30, height: 42))]
        + pair("biceps", .biceps, .capsule, CGRect(x: 23, y: 57, width: 14, height: 38), rotation: .degrees(6))
        + pair("quad", .quadriceps, .capsule, CGRect(x: 40, y: 124, width: 19, height: 60))
        + pair("shin", .calves, .capsule, CGRect(x: 42, y: 188, width: 14, height: 46))

    private static let back: [BodyRegion] = [
        BodyRegion(id: "traps", group: .back, kind: .rounded(7), rect: CGRect(x: 44, y: 33, width: 32, height: 15)),
        BodyRegion(id: "lats", group: .back, kind: .rounded(11), rect: CGRect(x: 37, y: 47, width: 46, height: 40)),
        BodyRegion(id: "lowerBack", group: .back, kind: .rounded(7), rect: CGRect(x: 46, y: 88, width: 28, height: 20)),
    ]
        + pair("rearDelt", .shoulders, .ellipse, CGRect(x: 28, y: 38, width: 22, height: 20))
        + pair("triceps", .triceps, .capsule, CGRect(x: 23, y: 57, width: 14, height: 38), rotation: .degrees(6))
        + pair("glute", .glutes, .ellipse, CGRect(x: 40, y: 106, width: 21, height: 27))
        + pair("hamstring", .hamstrings, .capsule, CGRect(x: 40, y: 134, width: 19, height: 52))
        + pair("calf", .calves, .capsule, CGRect(x: 41, y: 188, width: 16, height: 46))
}

/// 1面分の全身図。部位を叩くと選ばれる。
struct MuscleBodyFigure: View {
    let side: BodySide
    let levels: [MuscleGroup: MuscleVolumeLevel]
    @Binding var selected: MuscleGroup?

    var body: some View {
        GeometryReader { proxy in
            let scale = min(
                proxy.size.width / BodyRegion.canvas.width,
                proxy.size.height / BodyRegion.canvas.height
            )
            ZStack(alignment: .topLeading) {
                ForEach(BodyRegion.regions(for: side)) { region in
                    regionView(region, scale: scale)
                }
            }
            .frame(width: BodyRegion.canvas.width * scale, height: BodyRegion.canvas.height * scale)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .aspectRatio(BodyRegion.canvas.width / BodyRegion.canvas.height, contentMode: .fit)
    }

    @ViewBuilder
    private func regionView(_ region: BodyRegion, scale: CGFloat) -> some View {
        let isSelected = region.group != nil && region.group == selected
        // 下地を不透明にして重ねる。半透明のまま重ねると、パーツの重なりが濃く見える。
        shape(region.kind)
            .fill(Color.liftraSurface)
            .overlay { shape(region.kind).fill(fill(for: region)) }
            .overlay {
                if region.group == nil {
                    shape(region.kind).stroke(Color.liftraHairline, lineWidth: 1)
                }
            }
            .overlay {
                if isSelected {
                    shape(region.kind).stroke(Color.liftraVoice, lineWidth: 2.5)
                }
            }
            .frame(width: region.rect.width * scale, height: region.rect.height * scale)
            .rotationEffect(region.rotation)
            .position(x: region.rect.midX * scale, y: region.rect.midY * scale)
            .onTapGesture {
                guard let group = region.group else { return }
                selected = selected == group ? nil : group
            }
    }

    private func shape(_ kind: BodyRegion.Kind) -> AnyShape {
        switch kind {
        case .ellipse: AnyShape(Ellipse())
        case .capsule: AnyShape(Capsule())
        case .rounded(let radius): AnyShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
        }
    }

    private func fill(for region: BodyRegion) -> Color {
        guard let group = region.group else { return Color.clear }
        return (levels[group] ?? .none).color
    }
}

extension MuscleVolumeLevel {
    /// 黒＝やったこと（DesignTokens）に合わせ、やった量を黒の濃さで表す。
    var color: Color {
        switch self {
        case .none: Color.liftraHairline
        case .low: Color.liftraInk.opacity(0.25)
        case .moderate: Color.liftraInk.opacity(0.55)
        case .enough: Color.liftraInk
        }
    }

    var title: LocalizedStringResource {
        switch self {
        case .none: "None"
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

    private var levels: [MuscleGroup: MuscleVolumeLevel] {
        setsPerWeek.mapValues(MuscleVolumeLevel.init(setsPerWeek:))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.m) {
            SectionLabel(title: "Muscle Map")
            VStack(spacing: Spacing.m) {
                HStack(alignment: .top, spacing: Spacing.l) {
                    ForEach(BodySide.allCases, id: \.self) { side in
                        VStack(spacing: Spacing.xs) {
                            MuscleBodyFigure(side: side, levels: levels, selected: $selected)
                                .frame(maxHeight: 260)
                            Text(side.title)
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(Color.liftraSecondaryText)
                        }
                    }
                }
                // 図は VoiceOver では1つにまとめ、足りない部位を読む。数字は下の一覧で読める。
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(Text("Muscle map"))
                .accessibilityValue(summaryText)
                detail
                legend
            }
            .liftraCard()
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
            Text("Tap a muscle to see its sets.")
                .font(.subheadline)
                .foregroundStyle(Color.liftraSecondaryText)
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
                Circle().fill(level.color).frame(width: 10, height: 10)
                Text(level.title)
                    .font(.caption)
                    .foregroundStyle(Color.liftraSecondaryText)
                    .fixedSize()
            }
        }
    }
}
