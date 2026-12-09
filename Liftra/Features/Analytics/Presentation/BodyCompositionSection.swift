import SwiftUI

/// ヘルスケアにある最新の体重と体脂肪率（Issue #42, #65）。
struct BodyCompositionSection: View {
    let state: BodyCompositionState
    let onConnect: () -> Void

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        switch state {
        case .hidden:
            EmptyView()
        case .needsAccess:
            VStack(alignment: .leading, spacing: Spacing.m) {
                header
                connectPrompt
            }
        case .loaded(let composition):
            VStack(alignment: .leading, spacing: Spacing.m) {
                header
                tiles(for: composition)
                if composition == .empty {
                    Text("No weight or body fat in the Health app yet. If you have recorded them, check that Liftra can read them: in the Health app, open your profile, then Apps under Privacy > Liftra.")
                        .font(.footnote)
                        .foregroundStyle(Color.liftraSecondaryText)
                }
            }
        }
    }

    // 上の期間の切り替えが効かないことを見出しで示す（Issue #84）。
    private var header: some View {
        VStack(alignment: .leading, spacing: Spacing.xs) {
            SectionLabel(title: "Body")
            Text("Latest from Apple Health. Not affected by the period above.")
                .font(.caption)
                .foregroundStyle(Color.liftraSecondaryText)
        }
    }

    // 未連携のうちは「—」の枠を出さない。VoiceOver が「データなし」と読み、記録が無いと誤解されるため。
    private var connectPrompt: some View {
        VStack(alignment: .leading, spacing: Spacing.s) {
            Button(action: onConnect) {
                Label("Connect to Apple Health", systemImage: "heart.text.square")
            }
            .buttonStyle(.bordered)
            .accessibilityHint(Text("Asks for access to the Health app"))
            Text("Shows your latest weight and body fat from the Health app.")
                .font(.footnote)
                .foregroundStyle(Color.liftraSecondaryText)
        }
    }

    private func tiles(for composition: BodyComposition) -> some View {
        // 大きな文字では横に2枚並べると値が収まらないので、縦に積む。
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(spacing: Spacing.m))
            : AnyLayout(HStackLayout(alignment: .top, spacing: Spacing.m))
        return layout {
            tile(
                title: "Body Weight",
                systemImage: "scalemass",
                value: composition.weightKg.map { "\(WorkoutFormat.estimate($0.value)) kg" },
                measuredAt: composition.weightKg?.measuredAt
            )
            tile(
                title: "Body Fat",
                systemImage: "percent",
                value: composition.bodyFatRatio.map {
                    $0.value.formatted(.percent.precision(.fractionLength(0...1)))
                },
                measuredAt: composition.bodyFatRatio?.measuredAt
            )
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    private func tile(
        title: LocalizedStringResource,
        systemImage: String,
        value: String?,
        measuredAt: Date?
    ) -> some View {
        VStack(alignment: .leading, spacing: Spacing.xs) {
            Label(title, systemImage: systemImage)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Color.liftraSecondaryText)
            Text(verbatim: value ?? "—")
                .font(.liftraNumber(.title, weight: .bold))
                .foregroundStyle(value == nil ? Color.liftraTertiary : .primary)
            if let measuredAt {
                Text(WorkoutFormat.shortDate(measuredAt))
                    .font(.caption)
                    .foregroundStyle(Color.liftraSecondaryText)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .liftraCard()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(title))
        .accessibilityValue(accessibilityValue(value: value, measuredAt: measuredAt))
    }

    private func accessibilityValue(value: String?, measuredAt: Date?) -> Text {
        guard let value else { return Text("No data") }
        guard let measuredAt else { return Text(verbatim: value) }
        let date = measuredAt.formatted(date: .long, time: .omitted)
        return Text("\(value), measured \(date)")
    }
}
