import SwiftUI

/// 種目で鍛える筋肉を、主働筋は濃く・補助筋は薄く塗った前後の全身図（Issue #37）。
/// 色だけに頼らないよう、図の下に筋肉名の一覧を添えて使う。
struct ExerciseMuscleFigure: View {
    let primary: Muscle?
    let secondary: [Muscle]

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
        for part in figure.parts {
            let path = part.path.applying(transform)
            context.fill(path, with: .color(fill(for: part.muscle)))
            context.stroke(path, with: .color(Color.liftraHairline), lineWidth: 0.75)
        }
    }

    private func fill(for muscle: Muscle?) -> Color {
        guard let muscle else { return Color.liftraSurfaceSunken }
        if muscle == primary { return Color.liftraMuscle }
        if secondary.contains(muscle) { return Color.liftraMuscle.opacity(0.35) }
        return Color.liftraSurface
    }
}

/// 図の色の意味を、筋肉名と一緒に文字でも示す。
struct ExerciseMuscleLegend: View {
    let primary: Muscle?
    let secondary: [Muscle]

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.xs) {
            if let primary {
                row(title: "Primary", names: [primary], opacity: 1)
            }
            if !secondary.isEmpty {
                row(title: "Secondary", names: secondary, opacity: 0.35)
            }
            if primary == nil, secondary.isEmpty {
                Text("No muscle set")
                    .font(.subheadline)
                    .foregroundStyle(Color.liftraSecondaryText)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func row(title: LocalizedStringResource, names: [Muscle], opacity: Double) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: Spacing.s) {
            Circle()
                .fill(Color.liftraMuscle.opacity(opacity))
                .frame(width: 10, height: 10)
                .accessibilityHidden(true)
            Text("\(Text(title).bold())  \(names.map { String(localized: $0.displayName) }.joined(separator: " · "))")
                .font(.subheadline)
        }
        .accessibilityElement(children: .combine)
    }
}
