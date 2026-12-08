import SwiftUI

/// 起動画面のマークを少しのあいだ見せてから消す（Issue #76）。
/// 起動画面（Info.plist の UILaunchScreen）はアプリの準備ができた瞬間に消え、一瞬しか見えないため。
struct LaunchSplash: Equatable {
    let holdSeconds: Double
    let fadeSeconds: Double

    private static let hold = 1.0
    private static let fade = 0.3

    /// テストやデモデータの起動では出さない。待つ理由が無く、スクリーンショットや検証を遅らせるだけになる。
    static func make(reduceMotion: Bool, isAutomated: Bool) -> LaunchSplash? {
        guard !isAutomated else { return nil }
        return LaunchSplash(holdSeconds: hold, fadeSeconds: reduceMotion ? 0 : fade)
    }

    static var isRunningTests: Bool {
        ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil
    }
}

/// 起動画面と同じ見た目。UILaunchScreen は画像を元の大きさのまま画面の中央に置くので、それに合わせる。
struct LaunchSplashView: View {
    var body: some View {
        ZStack {
            Color.liftraBackground
            Image(.launchMark)
        }
        .ignoresSafeArea()
        .accessibilityHidden(true)
    }
}
