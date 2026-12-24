import SwiftUI

struct CardModifier: ViewModifier {
    @Environment(\.colorSchemeContrast) private var contrast

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: Radius.card, style: .continuous)
        content
            .padding(Spacing.l)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background {
                shape.fill(Color.liftraSurface)
                    .shadow(color: .black.opacity(0.045), radius: 8, y: 4)
            }
            // 地と白のカードは約 1.08:1 で境目が見えないため、細い枠で区切る。
            .overlay(shape.strokeBorder(contrast == .increased ? Color.liftraSecondaryText : Color.liftraHairline, lineWidth: 0.8))
    }
}

extension View {
    func liftraCard() -> some View {
        modifier(CardModifier())
    }

    /// 結論を先に見せる黒いカード。色を直書きせず暗いモードのカードを使うと、暗いモードでも枠で地と分かれる。
    func liftraInverseCard() -> some View {
        liftraCard().environment(\.colorScheme, .dark)
    }
}

/// 画面で唯一の朱の主ボタン。朱の面に白字は 3.29:1 で読みにくいため、文字は黒にする。
struct PrimaryButtonStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline.bold())
            .foregroundStyle(Color.liftraOnVoice)
            .frame(maxWidth: .infinity, minHeight: Layout.primaryButtonHeight)
            .background(Color.liftraVoice, in: RoundedRectangle(cornerRadius: Radius.control, style: .continuous))
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.98 : 1)
            .animation(reduceMotion ? nil : .easeOut(duration: 0.12), value: configuration.isPressed)
            .opacity(isEnabled ? (configuration.isPressed ? 0.8 : 1) : 0.4)
            .contentShape(Rectangle())
    }
}

/// 黒の面の強い副ボタン（スキップ・終了など）。
struct InkButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline)
            .foregroundStyle(Color.liftraOnPrimary)
            .padding(.horizontal, Spacing.m)
            .frame(minHeight: Layout.minTapTarget)
            .background(Color.liftraInk, in: RoundedRectangle(cornerRadius: Radius.control, style: .continuous))
            .opacity(isEnabled ? (configuration.isPressed ? 0.8 : 1) : 0.4)
            .contentShape(Rectangle())
    }
}

extension ButtonStyle where Self == PrimaryButtonStyle {
    static var liftraPrimary: PrimaryButtonStyle { PrimaryButtonStyle() }
}

extension ButtonStyle where Self == InkButtonStyle {
    static var liftraInk: InkButtonStyle { InkButtonStyle() }
}

struct SectionLabel: View {
    let title: LocalizedStringResource

    var body: some View {
        // 朱は「いま」に取っておくため、見出しには付けない（docs/ui-spec-phase4.md 1章）。
        Text(title)
            .font(.subheadline.bold())
            .textCase(.uppercase)
            .foregroundStyle(Color.liftraInk)
            .accessibilityAddTraits(.isHeader)
    }
}

/// 自己ベストの印。朱は「いま」に取っておくため、黒の反転バッジにする。
struct PersonalRecordBadge: View {
    let title: LocalizedStringResource
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        Text(title)
            .font(.caption2.weight(.bold))
            .foregroundStyle(Color.liftraOnPrimary)
            .padding(.horizontal, Spacing.s)
            .padding(.vertical, 2)
            .background(Color.liftraInk, in: shape)
    }

    /// 大きい文字で2行に折り返すと、カプセル形では角の文字が欠けるため角丸にする（#136）。
    private var shape: AnyShape {
        dynamicTypeSize.isAccessibilitySize ? AnyShape(RoundedRectangle(cornerRadius: Radius.control, style: .continuous)) : AnyShape(Capsule())
    }
}

/// 数値と単位。見た目は単位を小さくし、VoiceOver では「82.5 kg」と1つに読ませる。
struct MetricText: View {
    let value: String
    let unit: String
    var valueFont: Font = .liftraNumber(.title2)

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 2) {
            Text(value).font(valueFont)
            if !unit.isEmpty {
                Text(unit)
                    .font(.footnote.weight(.medium))
                    .foregroundStyle(Color.liftraSecondaryText)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: unit.isEmpty ? value : "\(value) \(unit)"))
    }
}
