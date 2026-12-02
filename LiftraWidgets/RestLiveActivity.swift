import ActivityKit
import SwiftUI
import WidgetKit

/// 休憩中のロック画面と Dynamic Island（設計書 5 章のモック）。中身のビューは Shared/RestActivityViews.swift。
struct RestLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: RestActivityAttributes.self) { context in
            RestLockScreenView(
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
    }
}
