import ActivityKit
import SwiftUI
import WidgetKit

/// 休憩中のロック画面と Dynamic Island（設計書 5 章のモック）。中身のビューは Shared/RestActivityViews.swift。
struct RestLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: RestActivityAttributes.self) { context in
            RestActivityContent(
                workoutName: context.attributes.workoutName,
                state: context.state,
                isStale: context.isStale
            )
            .activityBackgroundTint(Color.black.opacity(0.85))
            .activitySystemActionForegroundColor(RestActivityStyle.lime)
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    RestIslandLeading()
                }
                DynamicIslandExpandedRegion(.trailing) {
                    RestIslandTrailing(state: context.state)
                }
                DynamicIslandExpandedRegion(.center) {
                    RestIslandCenter(state: context.state)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    RestIslandBottom(state: context.state)
                }
            } compactLeading: {
                RestIslandIcon()
            } compactTrailing: {
                RestIslandCompactTrailing(state: context.state)
            } minimal: {
                RestIslandIcon()
            }
        }
        // 付けないと Apple Watch の Smart Stack には Dynamic Island のコンパクト表示が流用される。
        .supplementalActivityFamilies([.small])
    }
}

/// ロック画面と Apple Watch の Smart Stack は同じクロージャで描かれるため、ファミリーで出し分ける。
private struct RestActivityContent: View {
    let workoutName: String
    let state: RestActivityAttributes.ContentState
    let isStale: Bool

    @Environment(\.activityFamily) private var activityFamily

    var body: some View {
        switch activityFamily {
        case .small:
            RestWatchView(state: state, isStale: isStale)
        default:
            RestLockScreenView(workoutName: workoutName, state: state, isStale: isStale)
        }
    }
}
