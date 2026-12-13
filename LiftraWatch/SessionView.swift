import SwiftUI

/// Watch の画面。実施中なら今のトレーニング、休憩中なら残り時間のリング、それ以外は開始の案内を出す。
struct SessionView: View {
    let snapshot: WatchSnapshot?

    var body: some View {
        if let session = snapshot?.session {
            ActiveSessionView(session: session)
        } else {
            NotStartedView()
        }
    }
}

private struct NotStartedView: View {
    var body: some View {
        VStack(spacing: 8) {
            Image(systemName: "iphone")
                .font(.title2)
                .foregroundStyle(WatchStyle.lime)
                .accessibilityHidden(true)
            Text("Start a workout on your iPhone.")
                .font(.headline)
                .multilineTextAlignment(.center)
        }
        .padding()
        .dynamicTypeSize(...WatchStyle.maxTypeSize)
    }
}

private struct ActiveSessionView: View {
    let session: WatchSnapshot.Session

    var body: some View {
        // 休憩が終わる時刻に描き直し、リングから次のセットの表示へ戻す。
        // 開始時刻も入れる。予定が終了時刻だけだと、最初の描画の時刻が終了時刻になりリングが出ない。
        TimelineView(.explicit(session.rest.map { [$0.startedAt, $0.endsAt] } ?? [])) { context in
            ScrollView {
                VStack(alignment: .leading, spacing: 6) {
                    if let rest = session.rest, rest.endsAt > context.date {
                        RestRing(rest: rest)
                            .frame(maxWidth: .infinity)
                    }
                    SessionSummary(session: session)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .dynamicTypeSize(...WatchStyle.maxTypeSize)
            }
            .navigationTitle(session.title)
        }
    }
}

private struct SessionSummary: View {
    let session: WatchSnapshot.Session

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .firstTextBaseline) {
                if let exerciseName = session.exerciseName {
                    // セット数と横に並ぶため幅が狭い。行数を絞ると長い種目名が切れるので、スクロールに任せて折り返す。
                    Text(exerciseName)
                        .font(.headline)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 4)
                }
                Text(session.progressText)
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .fixedSize()
            }
            if let nextSetText = session.nextSetText {
                // 1行に収めると末尾の回数が「…」で切れるため、2行まで折り返す。
                Text(nextSetText)
                    .font(.system(.title3, design: .rounded, weight: .bold).monospacedDigit())
                    .foregroundStyle(WatchStyle.lime)
                    .lineLimit(2)
                    .minimumScaleFactor(0.8)
            }
            if let previousText = session.previousText {
                Text(previousText)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
        .accessibilityElement(children: .combine)
    }
}

private struct RestRing: View {
    let rest: WatchSnapshot.Rest

    var body: some View {
        ProgressView(timerInterval: rest.startedAt...rest.endsAt, countsDown: true) {
            Text("Rest")
        } currentValueLabel: {
            Text(timerInterval: rest.startedAt...rest.endsAt, countsDown: true)
                .monospacedDigit()
        }
        .progressViewStyle(.circular)
        .tint(WatchStyle.lime)
    }
}

enum WatchStyle {
    /// Live Activity と同じ黄緑（Shared/RestActivityViews.swift の RestActivityStyle.lime）。
    /// あちらは ActivityKit を使うファイルにあり、Watch には取り込めない。
    static let lime = Color(red: 0xB7 / 255, green: 0xF7 / 255, blue: 0x6B / 255)
    /// 大きすぎる文字では1行に数文字しか入らず読みにくい。Live Activity の Watch 表示と同じ上限で止める。
    static let maxTypeSize = DynamicTypeSize.xxLarge
}

#Preview("実施中") {
    SessionView(snapshot: WatchSnapshot(
        sentAt: .now,
        session: WatchSnapshot.Session(
            title: "Push",
            exerciseName: "ベンチプレス",
            progressText: "セット 2 / 3",
            nextSetText: "60kg × 10回",
            previousText: "前回 57.5kg × 10回",
            rest: nil
        )
    ))
}

#Preview("休憩中") {
    SessionView(snapshot: WatchSnapshot(
        sentAt: .now,
        session: WatchSnapshot.Session(
            title: "Push",
            exerciseName: "ベンチプレス",
            progressText: "セット 2 / 3",
            nextSetText: "60kg × 10回",
            previousText: "前回 57.5kg × 10回",
            rest: WatchSnapshot.Rest(startedAt: .now, endsAt: .now.addingTimeInterval(90))
        )
    ))
}

#Preview("未開始") {
    SessionView(snapshot: nil)
}
