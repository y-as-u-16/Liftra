import SwiftUI

/// 休憩の残り時間と次のセット（設計書 3.3 の REST TIMER）。終了予定時刻から毎秒計算して表示する。
struct RestBar: View {
    let rest: RestTimer
    let next: NextSet?
    let onExtend: () -> Void
    let onSkip: () -> Void

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            if rest.isRunning(at: context.date) {
                content(now: context.date)
            }
        }
    }

    private func content(now: Date) -> some View {
        HStack(spacing: Spacing.m) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Rest")
                    .font(.caption.weight(.semibold))
                    .textCase(.uppercase)
                    .foregroundStyle(Color.liftraSecondaryText)
                Text(timerInterval: now...rest.endsAt, countsDown: true)
                    .font(.liftraNumber(.largeTitle, weight: .bold))
                    .contentTransition(.numericText(countsDown: true))
                if next != nil {
                    Text(RestMessages.next(next))
                        .font(.footnote)
                        .foregroundStyle(Color.liftraSecondaryText)
                        .lineLimit(2)
                }
            }
            Spacer()
            Button("+30s", action: onExtend)
                .font(.headline.monospacedDigit())
                .padding(.horizontal, Spacing.m)
                .frame(minWidth: 64, minHeight: Layout.minTapTarget)
                .background(Color.liftraBackground, in: RoundedRectangle(cornerRadius: Radius.control, style: .continuous))
                .accessibilityLabel(Text("Add 30 seconds"))
            Button("Skip", action: onSkip)
                .font(.headline)
                .foregroundStyle(Color.liftraOnPrimary)
                .padding(.horizontal, Spacing.m)
                .frame(minWidth: 64, minHeight: Layout.minTapTarget)
                .background(Color.accentColor, in: RoundedRectangle(cornerRadius: Radius.control, style: .continuous))
                .accessibilityLabel(Text("Skip rest"))
        }
        .buttonStyle(.plain)
        .liftraCard()
        .shadow(color: .black.opacity(0.08), radius: 12, y: 4)
        .padding(.horizontal, Spacing.l)
        .padding(.bottom, Spacing.s)
    }
}
