import ActivityKit
import AppIntents
import Foundation

/// 休憩中の Live Activity（ロック画面・Dynamic Island）に渡す値。アプリとウィジェットの両方で使う。
/// 文言はアプリ側で組み立ててから渡す。ウィジェットは Domain を持たないため。
struct RestActivityAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        var startedAt: Date
        var endsAt: Date
        /// 「次はデッドリフト 120kg × 5回」
        var nextSetText: String
        /// 「セット 2 / 3」
        var progressText: String
    }

    var workoutName: String
}

/// ロック画面のボタンから休憩を操作するための窓口。実体はアプリが登録する
///（LiveActivityIntent はアプリのプロセスで実行されるため、ウィジェットに保存の仕組みを持ち込まずに済む）。
final class RestTimerControl: Sendable {
    let extend: @Sendable () async throws -> Void
    let skip: @Sendable () async throws -> Void

    init(extend: @escaping @Sendable () async throws -> Void, skip: @escaping @Sendable () async throws -> Void) {
        self.extend = extend
        self.skip = skip
    }
}

struct ExtendRestLiveActivityIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "Add 30 seconds"
    static let isDiscoverable = false

    @Dependency private var control: RestTimerControl

    func perform() async throws -> some IntentResult {
        try await control.extend()
        return .result()
    }
}

struct SkipRestLiveActivityIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "Skip rest"
    static let isDiscoverable = false

    @Dependency private var control: RestTimerControl

    func perform() async throws -> some IntentResult {
        try await control.skip()
        return .result()
    }
}
