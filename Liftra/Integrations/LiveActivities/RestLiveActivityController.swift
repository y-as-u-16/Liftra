import ActivityKit
import Foundation

/// 実施中トレーニングの休憩に合わせて、Live Activity を開始・更新・終了する（設計書 5 章）。
/// 休憩の通知と同じく、保存のたびに最新の値から合わせ直す。
struct RestLiveActivityController: Sendable {
    private let now: @Sendable () -> Date

    init(now: @escaping @Sendable () -> Date = Date.init) {
        self.now = now
    }

    func sync(_ workout: Workout?) async {
        let date = now()
        guard let workout, let rest = workout.rest, rest.isRunning(at: date) else {
            await endAll()
            return
        }
        let state = Self.state(for: workout, rest: rest)
        let content = ActivityContent(state: state, staleDate: rest.endsAt)

        // 同じトレーニングの表示は1つだけ残して更新する。前のトレーニングの残りや重複は終わらせる。
        var kept: Activity<RestActivityAttributes>?
        for activity in Activity<RestActivityAttributes>.activities {
            if kept == nil, activity.attributes.workoutName == workout.name {
                kept = activity
            } else {
                await activity.end(nil, dismissalPolicy: .immediate)
            }
        }
        if let kept {
            await kept.update(content)
            return
        }
        guard ActivityAuthorizationInfo().areActivitiesEnabled else { return }
        // 開始に失敗しても記録そのものは成功しているため、表示が出ないだけにとどめる。
        _ = try? Activity.request(
            attributes: RestActivityAttributes(workoutName: workout.name),
            content: content
        )
    }

    static func state(for workout: Workout, rest: RestTimer) -> RestActivityAttributes.ContentState {
        let next = workout.nextSet
        let progress: String
        if let next, let number = next.number {
            progress = String(localized: "Set \(number) / \(next.plannedCount)")
        } else {
            progress = String(localized: "\(workout.completedSetCount) sets done")
        }
        return RestActivityAttributes.ContentState(
            startedAt: rest.startedAt,
            endsAt: rest.endsAt,
            nextSetText: String(localized: RestMessages.next(next)),
            progressText: progress
        )
    }

    private func endAll() async {
        for activity in Activity<RestActivityAttributes>.activities {
            await activity.end(nil, dismissalPolicy: .immediate)
        }
    }
}
