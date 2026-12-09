import SwiftUI

/// 起動画面のマークを少しのあいだ見せてから消す（Issue #76）。
/// 起動画面（Info.plist の UILaunchScreen）はアプリの準備ができた瞬間に消え、一瞬しか見えないため。
struct LaunchSplash: Equatable {
    let holdSeconds: Double
    let fadeSeconds: Double

    private static let hold = 0.35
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
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        ZStack {
            Color.liftraBackground
            mark
        }
        .ignoresSafeArea()
        .accessibilityHidden(true)
    }

    @ViewBuilder private var mark: some View {
        let traits = UITraitCollection(userInterfaceStyle: colorScheme == .dark ? .dark : .light)
        if let image = UIImage(resource: .launchMark).imageAsset?.image(with: traits).readAsDisplayP3() {
            Image(uiImage: image)
        } else {
            Image(.launchMark)
        }
    }
}

extension UIImage {
    /// 起動画面は画像の数値を Display P3 として出す（design/export-launch-mark.swift）。同じ読み方にして色を揃える。
    func readAsDisplayP3() -> UIImage? {
        guard let displayP3 = CGColorSpace(name: CGColorSpace.displayP3),
              let reinterpreted = cgImage?.copy(colorSpace: displayP3) else { return nil }
        return UIImage(cgImage: reinterpreted, scale: scale, orientation: imageOrientation)
    }
}
