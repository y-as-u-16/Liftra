import AppIntents
import SwiftUI

// ActivityViewContext はウィジェットの外で作れないため、値だけを受け取る形にしてアプリ側でも画像に書き出せるようにする。

enum RestActivityStyle {
    // ウィジェットからはアプリの AccentColor を参照できないため、同じ値を複製している。
    static let lime = Color(red: 0xB7 / 255, green: 0xF7 / 255, blue: 0x6B / 255)
    // 展開した Dynamic Island は高さが約 160pt までのため、文字の拡大に上限を付ける。
    static let maxTypeSize = DynamicTypeSize.xxLarge
}

struct RestCountdownText: View {
    let state: RestActivityAttributes.ContentState

    var body: some View {
        Text(timerInterval: state.startedAt...state.endsAt, countsDown: true)
    }
}

struct RestLockScreenView: View {
    let workoutName: String
    let state: RestActivityAttributes.ContentState
    let isStale: Bool

    var body: some View {
        HStack(alignment: .center, spacing: 16) {
            VStack(alignment: .leading, spacing: 4) {
                Text("\(workoutName) · \(state.progressText)")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                RestCountdownText(state: state)
                    .font(.system(size: 44, weight: .bold, design: .rounded).monospacedDigit())
                    .foregroundStyle(RestActivityStyle.lime)
                Text(isStale ? String(localized: "Rest's over") : state.nextSetText)
                    .font(.footnote)
                    .foregroundStyle(.white)
                    .lineLimit(2)
                    .privacySensitive()
            }
            Spacer()
            // 休憩が終わった後のボタンは押しても効かないため出さない。
            if !isStale {
                RestControlButtons()
                    .frame(minWidth: 104)
                    .fixedSize()
            }
        }
        .padding(16)
        .dynamicTypeSize(...RestActivityStyle.maxTypeSize)
        // 背景は常に黒なので、ライトモードの端末でも文字色をダーク用にそろえる。
        .environment(\.colorScheme, .dark)
    }
}

/// `ActivityFamily.small`（Apple Watch の Smart Stack など）は狭く、ボタンの挙動も実機で確かめていないため、
/// 操作は載せず読むことに絞る。
struct RestWatchView: View {
    let state: RestActivityAttributes.ContentState
    let isStale: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Group {
                    if isStale {
                        Text("Rest's over")
                            .font(.headline)
                    } else {
                        RestCountdownText(state: state)
                            .font(.system(.title2, design: .rounded, weight: .bold).monospacedDigit())
                    }
                }
                .foregroundStyle(RestActivityStyle.lime)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                Spacer(minLength: 0)
                Text(state.progressText)
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .fixedSize()
            }
            // 長い種目名でも末尾の重量と回数が切れないように2行まで使う。
            Text(state.nextSetText)
                .font(.caption2)
                .foregroundStyle(.white)
                .lineLimit(2)
                .minimumScaleFactor(0.8)
                .privacySensitive()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(8)
        .accessibilityElement(children: .combine)
        .dynamicTypeSize(...RestActivityStyle.maxTypeSize)
        .environment(\.colorScheme, .dark)
    }
}

struct RestIslandLeading: View {
    var body: some View {
        Label("Rest", systemImage: "timer")
            .font(.caption.weight(.semibold))
            .foregroundStyle(RestActivityStyle.lime)
    }
}

struct RestIslandTrailing: View {
    let state: RestActivityAttributes.ContentState

    var body: some View {
        Text(state.progressText)
            .font(.caption)
            .foregroundStyle(.secondary)
    }
}

struct RestIslandCenter: View {
    let state: RestActivityAttributes.ContentState

    var body: some View {
        RestCountdownText(state: state)
            .multilineTextAlignment(.center)
            .font(.system(.largeTitle, design: .rounded, weight: .bold).monospacedDigit())
            .dynamicTypeSize(...RestActivityStyle.maxTypeSize)
    }
}

struct RestIslandBottom: View {
    let state: RestActivityAttributes.ContentState

    var body: some View {
        VStack(spacing: 8) {
            Text(state.nextSetText)
                .font(.footnote)
                .lineLimit(1)
                .privacySensitive()
            // 高さの上限に収めるため、ボタンは横に並べる。
            RestControlButtons(axis: .horizontal)
        }
        .dynamicTypeSize(...RestActivityStyle.maxTypeSize)
    }
}

struct RestIslandIcon: View {
    var body: some View {
        Image(systemName: "timer")
            .foregroundStyle(RestActivityStyle.lime)
            .accessibilityLabel(Text("Rest"))
    }
}

struct RestIslandCompactTrailing: View {
    let state: RestActivityAttributes.ContentState

    var body: some View {
        RestCountdownText(state: state)
            .multilineTextAlignment(.center)
            .font(.caption.monospacedDigit().weight(.semibold))
            .frame(maxWidth: 56)
            .foregroundStyle(RestActivityStyle.lime)
    }
}

struct RestControlButtons: View {
    var axis: Axis = .vertical

    var body: some View {
        let layout = axis == .vertical ? AnyLayout(VStackLayout(spacing: 8)) : AnyLayout(HStackLayout(spacing: 8))
        layout {
            Button(intent: ExtendRestLiveActivityIntent()) {
                label("+30s")
            }
            .tint(Color(white: 0.28))
            .accessibilityLabel(Text("+30 seconds"))
            Button(intent: SkipRestLiveActivityIntent()) {
                label("Skip")
            }
            .tint(RestActivityStyle.lime)
            .foregroundStyle(.black)
            .accessibilityLabel(Text("Skip rest"))
        }
        .buttonStyle(.borderedProminent)
        .controlSize(.large)
        .font(.subheadline.weight(.semibold))
    }

    private func label(_ key: LocalizedStringKey) -> some View {
        Text(key)
            .lineLimit(1)
            .minimumScaleFactor(0.8)
            .frame(maxWidth: .infinity)
    }
}
