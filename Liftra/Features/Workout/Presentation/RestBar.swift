import SwiftUI

/// 休憩の残り時間と次のセット（設計書 3.3 の REST TIMER）。終了予定時刻から毎秒計算して表示する。
struct RestBar: View {
    let rest: RestTimer
    let next: NextSet?
    let onExtend: () -> Void
    let onSkip: () -> Void
    @State private var finishedAt: Date?

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            if rest.isRunning(at: context.date) {
                content(now: context.date)
            }
        }
        // 設計書 11 章「タイマー終了で触覚」。通知はアプリを開いている間は鳴らないため、画面側で知らせる。
        .task(id: rest.endsAt) {
            let wait = rest.endsAt.timeIntervalSinceNow
            guard wait > 0 else { return }
            try? await Task.sleep(for: .seconds(wait))
            guard !Task.isCancelled else { return }
            finishedAt = rest.endsAt
            AccessibilityNotification.Announcement(String(localized: RestMessages.notificationTitle)).post()
        }
        .sensoryFeedback(.success, trigger: finishedAt)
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
                .background(Color.liftraSurfaceSunken, in: RoundedRectangle(cornerRadius: Radius.control, style: .continuous))
                .accessibilityLabel(Text("+30 seconds"))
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
