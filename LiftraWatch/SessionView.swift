import SwiftUI

/// Watch の画面。実施中なら今のトレーニング、休憩中なら残り時間のリング、それ以外は開始の案内を出す。
struct SessionView: View {
    let session: WatchSnapshot.Session?
    let pendingCount: Int
    let isBusy: Bool
    let perform: (WatchCommand.Action) -> Void

    var body: some View {
        if let session {
            ActiveSessionView(session: session, pendingCount: pendingCount, isBusy: isBusy, perform: perform)
        } else {
            NotStartedView(pendingCount: pendingCount)
        }
    }
}

private struct NotStartedView: View {
    let pendingCount: Int

    var body: some View {
        VStack(spacing: 8) {
            Image(systemName: "iphone")
                .font(.title2)
                .foregroundStyle(WatchStyle.lime)
                .accessibilityHidden(true)
            Text("Start a workout on your iPhone.")
                .font(.headline)
                .multilineTextAlignment(.center)
            PendingLabel(count: pendingCount)
        }
        .padding()
        .dynamicTypeSize(...WatchStyle.maxTypeSize)
    }
}

private struct ActiveSessionView: View {
    let session: WatchSnapshot.Session
    let pendingCount: Int
    let isBusy: Bool
    let perform: (WatchCommand.Action) -> Void

    var body: some View {
        // 休憩が終わる時刻に描き直し、リングから次のセットの表示へ戻す。
        // 開始時刻も入れる。予定が終了時刻だけだと、最初の描画の時刻が終了時刻になりリングが出ない。
        TimelineView(.explicit(session.rest.map { [$0.startedAt, $0.endsAt] } ?? [])) { context in
            ScrollView {
                VStack(alignment: .leading, spacing: 8) {
                    let rest = session.rest.flatMap { $0.endsAt > context.date ? $0 : nil }
                    if let rest {
                        RestPanel(rest: rest, perform: perform)
                            .disabled(isBusy)
                    }
                    if let next = session.upcoming.first {
                        // 次のセットに進んだら、調整中の値を捨てて新しい初期値から始める。
                        RecordPanel(next: next, isResting: rest != nil, isBusy: isBusy, perform: perform)
                            .id(next.setID)
                    } else {
                        Text(session.doneText)
                            .font(.headline)
                    }
                    if let last = session.last {
                        LastSetPanel(last: last, isPrimary: session.upcoming.isEmpty, perform: perform)
                            .disabled(isBusy)
                    }
                    PendingLabel(count: pendingCount)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .dynamicTypeSize(...WatchStyle.maxTypeSize)
            }
            .navigationTitle(session.title)
            .navigationBarTitleDisplayMode(.inline)
        }
    }
}

/// 圏外で記録した分が、まだ iPhone に届いていないことを知らせる。
private struct PendingLabel: View {
    let count: Int

    var body: some View {
        if count > 0 {
            Label("\(count) not on iPhone yet", systemImage: "iphone.slash")
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
    }
}

private struct LastSetPanel: View {
    let last: WatchSnapshot.LastSet
    /// 予定のセットが残っていなければ、もう1セット足すのが主な操作になる。
    let isPrimary: Bool
    let perform: (WatchCommand.Action) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            if let text = last.text {
                Text(verbatim: text)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            if let repeatAction = last.repeatAction {
                if isPrimary {
                    Button("Same Again") { perform(repeatAction) }
                        .buttonStyle(PrimaryButtonStyle())
                } else {
                    Button("Same Again", systemImage: "repeat") { perform(repeatAction) }
                }
            }
            Button("Undo Last Set", systemImage: "arrow.uturn.backward") {
                perform(.undoSet(recordedAt: last.recordedAt))
            }
        }
        .font(.footnote.weight(.semibold))
    }
}

private struct RestPanel: View {
    let rest: WatchSnapshot.Rest
    let perform: (WatchCommand.Action) -> Void

    var body: some View {
        VStack(spacing: 6) {
            ProgressView(timerInterval: rest.startedAt...rest.endsAt, countsDown: true) {
                Text("Rest")
            } currentValueLabel: {
                Text(timerInterval: rest.startedAt...rest.endsAt, countsDown: true)
                    .monospacedDigit()
            }
            .progressViewStyle(.circular)
            .tint(WatchStyle.lime)
            HStack {
                Button("+30 sec") { perform(.extendRest) }
                Button("Skip") { perform(.skipRest) }
            }
            .font(.footnote.weight(.semibold))
        }
        .frame(maxWidth: .infinity)
    }
}

struct PrimaryButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline)
            .foregroundStyle(WatchStyle.onVoice)
            .frame(maxWidth: .infinity, minHeight: 44)
            .background(WatchStyle.voice, in: .rect(cornerRadius: 14))
            .opacity(isEnabled ? (configuration.isPressed ? 0.8 : 1) : 0.4)
    }
}

enum WatchStyle {
    /// Live Activity と同じ黄緑（Shared/RestActivityViews.swift の RestActivityStyle.lime）。
    /// あちらは ActivityKit を使うファイルにあり、Watch には取り込めない。
    static let lime = Color(red: 0xB7 / 255, green: 0xF7 / 255, blue: 0x6B / 255)
    /// 主ボタンの朱（docs/ui-spec-phase4.md 2章の Voice と OnVoice）。1画面に1つだけ使う。
    static let voice = Color(red: 0xFF / 255, green: 0x4F / 255, blue: 0x1F / 255)
    static let onVoice = Color(red: 0x17 / 255, green: 0x18 / 255, blue: 0x1C / 255)
    /// 大きすぎる文字では1行に数文字しか入らず読みにくい。Live Activity の Watch 表示と同じ上限で止める。
    static let maxTypeSize = DynamicTypeSize.xxLarge
}

private extension WatchSnapshot.Session {
    static func preview(rest: WatchSnapshot.Rest? = nil, isDone: Bool = false) -> Self {
        let exercise = WatchExercise(workoutExerciseID: UUID(), exerciseID: UUID(), name: "ベンチプレス")
        return WatchSnapshot.Session(
            workoutID: UUID(),
            title: "Push",
            upcoming: isDone ? [] : [WatchSnapshot.UpcomingSet(
                setID: UUID(),
                exercise: exercise,
                kind: "normal",
                progressText: "セット 2 / 3",
                weightKg: 60,
                reps: 10,
                carriesWeight: true,
                previousText: "前回 57.5kg × 10回"
            )],
            doneText: "3セット完了",
            last: WatchSnapshot.LastSet(
                exercise: exercise, kind: "normal", weightKg: 60, reps: 10, recordedAt: .now, text: "ベンチプレス 60kg × 10回"
            ),
            rest: rest
        )
    }
}

#Preview("実施中") {
    NavigationStack { SessionView(session: .preview(), pendingCount: 2, isBusy: false) { _ in } }
}

#Preview("休憩中") {
    NavigationStack {
        SessionView(
            session: .preview(rest: WatchSnapshot.Rest(startedAt: .now, endsAt: .now.addingTimeInterval(90))),
            pendingCount: 0,
            isBusy: false
        ) { _ in }
    }
}

#Preview("予定なし") {
    NavigationStack { SessionView(session: .preview(isDone: true), pendingCount: 0, isBusy: false) { _ in } }
}

#Preview("未開始") {
    SessionView(session: nil, pendingCount: 0, isBusy: false) { _ in }
}
