import SwiftUI

/// 体重と体脂肪率の枠（Issue #42）。ヘルスケアからの読み込みは署名の作り直しが要るため、次の段階で入れる。
struct BodyCompositionSection: View {
    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.m) {
            SectionLabel(title: "Body")
            HStack(spacing: Spacing.m) {
                tile(title: "Body Weight", systemImage: "scalemass")
                tile(title: "Body Fat", systemImage: "percent")
            }
            Label("Apple Health support is coming soon.", systemImage: "heart.text.square")
                .font(.footnote)
                .foregroundStyle(Color.liftraSecondaryText)
        }
    }

    private func tile(title: LocalizedStringResource, systemImage: String) -> some View {
        VStack(alignment: .leading, spacing: Spacing.xs) {
            Label(title, systemImage: systemImage)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Color.liftraSecondaryText)
            Text(verbatim: "—")
                .font(.liftraNumber(.title, weight: .bold))
                .foregroundStyle(Color.liftraTertiary)
                .accessibilityLabel(Text("No data"))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .liftraCard()
    }
}
