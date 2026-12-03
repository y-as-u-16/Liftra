import SwiftUI

struct CardModifier: ViewModifier {
    @Environment(\.colorSchemeContrast) private var contrast

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: Radius.card, style: .continuous)
        content
            .padding(Spacing.l)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.liftraSurface, in: shape)
            // 生成りの地と白のカードは 1.06:1 で境目が見えないため、細い枠で区切る。
            .overlay(shape.strokeBorder(contrast == .increased ? Color.liftraSecondaryText : Color.liftraHairline, lineWidth: 1))
    }
}

extension View {
    func liftraCard() -> some View {
        modifier(CardModifier())
    }
}

/// 画面で唯一の朱の主ボタン。朱の面に白字は 3.29:1 で読みにくいため、文字は黒にする。
struct PrimaryButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline)
            .foregroundStyle(Color.liftraOnVoice)
            .frame(maxWidth: .infinity, minHeight: Layout.primaryButtonHeight)
            .background(Color.liftraVoice, in: RoundedRectangle(cornerRadius: Radius.control, style: .continuous))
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
            .background(Color.accentColor, in: RoundedRectangle(cornerRadius: Radius.control, style: .continuous))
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
        Text(title)
            .font(.footnote.weight(.semibold))
            .textCase(.uppercase)
            .foregroundStyle(Color.liftraSecondaryText)
            .accessibilityAddTraits(.isHeader)
    }
}

/// 自己ベストの印。朱は「いま」に取っておくため、黒の反転バッジにする。
struct PersonalRecordBadge: View {
    let title: LocalizedStringResource

    var body: some View {
        Text(title)
            .font(.caption2.weight(.bold))
            .foregroundStyle(Color.liftraOnPrimary)
            .padding(.horizontal, Spacing.s)
            .padding(.vertical, 2)
            .background(Color.accentColor, in: Capsule())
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
