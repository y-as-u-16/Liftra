import GoogleMobileAds
import OSLog
import SwiftUI

/// スクロールする画面の途中に置く広告。届くまでと、届かなかったときは余白も含めて場所を取らない。
struct BannerAdSection: View {
    var maxHeight: CGFloat = 100
    /// 届いたときに下の内容が動くと押し間違える画面では、最初から場所を空けておく。
    var reservesSpace = false
    @Environment(\.bannerAdUnitID) private var unitID

    var body: some View {
        if let unitID {
            LoadedBannerAd(unitID: unitID, maxHeight: maxHeight, reservesSpace: reservesSpace)
        }
    }
}

private struct LoadedBannerAd: View {
    let unitID: String
    let maxHeight: CGFloat
    let reservesSpace: Bool
    @State private var width: CGFloat = 0
    @State private var state = BannerAdState()

    var body: some View {
        VStack(spacing: 0) {
            Color.clear
                .frame(maxWidth: .infinity)
                .frame(height: 0)
                .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
            if width > 0 {
                BannerAdRepresentable(
                    unitID: unitID,
                    width: width,
                    maxHeight: maxHeight,
                    onReceive: { state = state.received(height: $0) },
                    onFail: { state = state.failed() }
                )
                .id(BannerIdentity(width: width, attempt: state.attempt))
                .frame(width: width, height: openHeight, alignment: .top)
                .clipped()
            }
        }
        // 上下のボタンや日付と押し間違えないよう、場所を取っているときだけ間隔を空ける。
        .padding(.top, openHeight > 0 ? Spacing.xl : 0)
        .padding(.bottom, openHeight > 0 && reservesSpace ? Spacing.l : 0)
        .accessibilityHidden(!state.isVisible)
        .onAppear {
            // 閉じたあとで広告が届くと下の内容が動くため、場所を空けておく画面では読み直さない。
            guard !reservesSpace else { return }
            state = state.retriedIfFailed()
        }
    }

    private var openHeight: CGFloat {
        state.openHeight(reserving: reservesSpace ? maxHeight : nil)
    }
}

private struct BannerIdentity: Hashable {
    let width: CGFloat
    let attempt: Int
}

private struct BannerAdRepresentable: UIViewRepresentable {
    let unitID: String
    let width: CGFloat
    let maxHeight: CGFloat
    let onReceive: (CGFloat) -> Void
    let onFail: () -> Void

    // SDK は表示サイズが 0 の広告を読み込まない。広告は本来の大きさのまま、外側の箱だけを閉じておく。
    func makeUIView(context: Context) -> UIView {
        let banner = BannerView(adSize: inlineAdaptiveBanner(width: width, maxHeight: maxHeight))
        banner.adUnitID = unitID
        banner.delegate = context.coordinator
        let container = UIView()
        container.clipsToBounds = true
        container.addSubview(banner)
        banner.load(Request())
        return container
    }

    func updateUIView(_ container: UIView, context: Context) {
        context.coordinator.parent = self
    }

    func makeCoordinator() -> Coordinator { Coordinator(parent: self) }

    @MainActor
    final class Coordinator: NSObject, BannerViewDelegate {
        private static let logger = Logger(subsystem: "com.egi-engineer.Liftra", category: "Ads")
        var parent: BannerAdRepresentable

        init(parent: BannerAdRepresentable) {
            self.parent = parent
        }

        func bannerViewDidReceiveAd(_ bannerView: BannerView) {
            let height = bannerView.adSize.size.height
            bannerView.frame = CGRect(origin: .zero, size: bannerView.adSize.size)
            Self.logger.info("Banner loaded, height \(height)")
            parent.onReceive(height)
        }

        func bannerView(_ bannerView: BannerView, didFailToReceiveAdWithError error: any Error) {
            Self.logger.notice("Banner failed: \(error.localizedDescription, privacy: .public)")
            parent.onFail()
        }
    }
}
