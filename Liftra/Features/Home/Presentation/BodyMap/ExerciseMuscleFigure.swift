import SwiftUI

/// 種目で鍛える筋肉を、効き具合が強いほど濃く塗った前後の全身図（Issue #37, #75）。
/// 色だけに頼らないよう、図の下に筋肉名の一覧を添えて使う。
struct ExerciseMuscleFigure: View {
    let targets: [MuscleTarget]
    var outline = Color.liftraHairline

    var body: some View {
        HStack(alignment: .top, spacing: Spacing.m) {
            ForEach(BodySide.allCases, id: \.self) { side in
                Canvas { context, size in
                    draw(BodyMapFigure.of(side), in: &context, size: size)
                }
                .aspectRatio(BodyMapFigure.of(side).bounds.width / BodyMapFigure.of(side).bounds.height, contentMode: .fit)
                .frame(maxWidth: .infinity)
            }
        }
        .accessibilityHidden(true)
    }

    private func draw(_ figure: BodyMapFigure, in context: inout GraphicsContext, size: CGSize) {
        let transform = figure.transform(fitting: CGRect(origin: .zero, size: size))
        let emphasis = Dictionary(targets.map { ($0.muscle, $0.emphasis) }, uniquingKeysWith: max)
        for part in figure.parts {
            let path = part.path.applying(transform)
            context.fill(path, with: .color(Self.fill(for: part.muscle, emphasis: emphasis)))
            context.stroke(path, with: .color(outline), lineWidth: 0.75)
        }
    }

    static func fill(for muscle: Muscle?, emphasis: [Muscle: MuscleEmphasis]) -> Color {
        guard let muscle else { return Color.liftraSurfaceSunken }
        guard let level = emphasis[muscle] else { return Color.liftraSurface }
        return Color.liftraMuscle.opacity(level.figureOpacity)
    }
}

extension MuscleEmphasis {
    /// 少なめでも背景と見分けられるよう、集計の重みより少し濃くする。
    var figureOpacity: Double {
        switch self {
        case .high: 1
        case .medium: 0.6
        case .low: 0.35
        }
    }
}

/// 図の色の意味を、効き具合ごとの筋肉名で文字でも示す。
struct ExerciseMuscleLegend: View {
    let targets: [MuscleTarget]

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.xs) {
            ForEach(MuscleEmphasis.allCases.reversed(), id: \.self) { emphasis in
                let muscles = targets.filter { $0.emphasis == emphasis }.map(\.muscle)
                if !muscles.isEmpty {
                    row(emphasis: emphasis, muscles: muscles)
                }
            }
            if targets.isEmpty {
                Text("No muscle set")
                    .font(.subheadline)
                    .foregroundStyle(Color.liftraSecondaryText)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func row(emphasis: MuscleEmphasis, muscles: [Muscle]) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: Spacing.s) {
            Circle()
                .fill(Color.liftraMuscle.opacity(emphasis.figureOpacity))
                .frame(width: 10, height: 10)
                .accessibilityHidden(true)
            Text("\(Text(emphasis.displayName).bold())  \(muscles.map { String(localized: $0.displayName) }.formatted(.list(type: .and)))")
                .font(.subheadline)
        }
        .accessibilityElement(children: .combine)
    }
}
