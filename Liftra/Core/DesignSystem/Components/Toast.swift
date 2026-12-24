import SwiftUI

/// 終わったことを、手を止めずにその場で伝える短い知らせ。
struct Toast: Equatable, Identifiable {
    let id = UUID()
    let message: LocalizedStringResource
}

private struct ToastModifier: ViewModifier {
    @Binding var toast: Toast?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private static let duration = Duration.seconds(2)

    func body(content: Content) -> some View {
        content
            .overlay(alignment: .bottom) {
                if let toast {
                    Label { Text(toast.message) } icon: { Image(systemName: "checkmark.circle.fill") }
                        .font(.subheadline.bold())
                        .foregroundStyle(Color.liftraOnPrimary)
                        .padding(.horizontal, Spacing.l)
                        .padding(.vertical, Spacing.m)
                        .background(Color.liftraInk, in: RoundedRectangle(cornerRadius: Radius.card, style: .continuous))
                        .padding(Spacing.l)
                        .transition(reduceMotion ? .opacity : .move(edge: .bottom).combined(with: .opacity))
                        // 下の一覧の操作を遮らない。内容は読み上げで伝えている。
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                }
            }
            .animation(.easeOut(duration: 0.2), value: toast)
            .sensoryFeedback(.success, trigger: toast) { _, new in new != nil }
            .task(id: toast?.id) {
                guard let toast else { return }
                announce(toast.message)
                try? await Task.sleep(for: Self.duration)
                guard !Task.isCancelled else { return }
                self.toast = nil
            }
            // 表示中に別のタブへ移ると task が止まり、戻ったときにもう一度出てしまう。
            .onDisappear { toast = nil }
    }

    private func announce(_ message: LocalizedStringResource) {
        var announcement = AttributedString(localized: message)
        // 押したボタンの読み上げに消されないよう優先させる。
        announcement.accessibilitySpeechAnnouncementPriority = .high
        AccessibilityNotification.Announcement(announcement).post()
    }
}

extension View {
    func toast(_ toast: Binding<Toast?>) -> some View {
        modifier(ToastModifier(toast: toast))
    }
}
