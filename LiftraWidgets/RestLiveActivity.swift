import ActivityKit
import AppIntents
import SwiftUI
import WidgetKit

/// 休憩中のロック画面と Dynamic Island（設計書 5 章のモック）。
struct RestLiveActivity: Widget {
    private static let lime = Color(red: 0xB7 / 255, green: 0xF7 / 255, blue: 0x6B / 255)

    var body: some WidgetConfiguration {
        ActivityConfiguration(for: RestActivityAttributes.self) { context in
            LockScreenView(context: context)
                // 背景は常に黒なので、ライトモードの端末でも文字色をダーク用にそろえる。
                .environment(\.colorScheme, .dark)
                .activityBackgroundTint(Color.black.opacity(0.85))
                .activitySystemActionForegroundColor(Self.lime)
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    Label("Rest", systemImage: "timer")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(Self.lime)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    Text(context.state.progressText)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                DynamicIslandExpandedRegion(.center) {
                    countdown(context.state)
                        .font(.system(.largeTitle, design: .rounded, weight: .bold).monospacedDigit())
                }
                DynamicIslandExpandedRegion(.bottom) {
                    VStack(spacing: 8) {
                        Text(context.state.nextSetText)
                            .font(.footnote)
                            .lineLimit(1)
                        ControlButtons(tint: Self.lime)
                    }
                }
            } compactLeading: {
                Image(systemName: "timer")
                    .foregroundStyle(Self.lime)
                    .accessibilityLabel(Text("Rest"))
            } compactTrailing: {
                countdown(context.state)
                    .font(.caption.monospacedDigit().weight(.semibold))
                    .frame(maxWidth: 56)
                    .foregroundStyle(Self.lime)
            } minimal: {
                Image(systemName: "timer")
                    .foregroundStyle(Self.lime)
                    .accessibilityLabel(Text("Rest"))
            }
        }
    }

    private func countdown(_ state: RestActivityAttributes.ContentState) -> some View {
        Text(timerInterval: state.startedAt...state.endsAt, countsDown: true)
            .multilineTextAlignment(.center)
    }

    private struct LockScreenView: View {
        let context: ActivityViewContext<RestActivityAttributes>

        var body: some View {
            HStack(alignment: .center, spacing: 16) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("\(context.attributes.workoutName) · \(context.state.progressText)")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                    Text(timerInterval: context.state.startedAt...context.state.endsAt, countsDown: true)
                        .font(.system(size: 44, weight: .bold, design: .rounded).monospacedDigit())
                        .foregroundStyle(RestLiveActivity.lime)
                    Text(context.isStale ? String(localized: "Rest's over") : context.state.nextSetText)
                        .font(.footnote)
                        .foregroundStyle(.white)
                        .lineLimit(2)
                        .privacySensitive()
                }
                Spacer()
                // 休憩が終わった後のボタンは押しても効かないため出さない。
                if !context.isStale {
                    ControlButtons(tint: RestLiveActivity.lime)
                        .frame(width: 104)
                }
            }
            .padding(16)
        }
    }

    private struct ControlButtons: View {
        let tint: Color

        var body: some View {
            VStack(spacing: 8) {
                Button(intent: ExtendRestLiveActivityIntent()) {
                    Text("+30s").frame(maxWidth: .infinity)
                    .accessibilityLabel(Text("+30 seconds"))
                }
                .tint(Color(white: 0.28))
                Button(intent: SkipRestLiveActivityIntent()) {
                    Text("Skip").frame(maxWidth: .infinity)
                }
                .tint(tint)
                .foregroundStyle(.black)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .font(.subheadline.weight(.semibold))
        }
    }
}
