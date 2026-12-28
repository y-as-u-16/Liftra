import AppIntents
import SwiftUI

@main
struct LiftraApp: App {
    private let provider: DependencyProvider
    @State private var adsGate: AdsGate
    @State private var adFreeStore: AdFreeStore
    @AppStorage(AppearancePreference.storageKey) private var appearance = AppearancePreference.system
    @State private var splash: LaunchSplash?

    init() {
        #if DEBUG
        let demo = DemoData.provider(forLaunchScenario: UserDefaults.standard.string(forKey: DemoData.launchKey))
        let isDemo = demo != nil
        let provider = demo ?? DependencyProvider.live()
        #else
        let isDemo = false
        let provider = DependencyProvider.live()
        #endif
        self.provider = provider
        let adFreeStore = AdFreeStore(client: LaunchSplash.isRunningTests ? .inactive : .live)
        _adFreeStore = State(initialValue: adFreeStore)
        _adsGate = State(initialValue: AdsGate(
            resolveUnitID: {
                await AdsConfiguration.bannerUnitID(
                    infoValue: Bundle.main.object(forInfoDictionaryKey: AdsConfiguration.bannerUnitIDKey),
                    isRunningTests: LaunchSplash.isRunningTests,
                    isDemo: isDemo,
                    showsAdsInDemo: UserDefaults.standard.bool(forKey: AdsConfiguration.demoAdsKey),
                    isDebugBuild: AdsConfiguration.isDebugBuild,
                    readDistribution: { await AppDistribution.read() }
                )
            },
            client: .live,
            allowsAds: { adFreeStore.allowsAds }
        ))
        _splash = State(initialValue: LaunchSplash.make(
            reduceMotion: UIAccessibility.isReduceMotionEnabled,
            isAutomated: isDemo || LaunchSplash.isRunningTests
        ))
        // Siri はアプリを画面なしで起動して Intent を実行する。そのときも init は通るので、ここで登録する。
        AppDependencyManager.shared.add(dependency: provider)
        // ロック画面の +30 秒・スキップはアプリのプロセスで実行される（LiveActivityIntent）。
        AppDependencyManager.shared.add(dependency: RestTimerControl(
            extend: { _ = try await provider.dependencies().restTimer.extend() },
            skip: { _ = try await provider.dependencies().restTimer.skip() }
        ))
    }

    var body: some Scene {
        WindowGroup {
            Group {
                switch provider.result {
                case .success(let dependencies):
                    RootView(dependencies: dependencies, adsGate: adsGate, adFreeStore: adFreeStore) {
                        LiftraShortcuts.updateAppShortcutParameters()
                    }
                    .tint(Color.liftraInk)
                case .failure:
                    StoreUnavailableView()
                }
            }
            .overlay {
                if splash != nil {
                    LaunchSplashView()
                        .transition(.opacity)
                }
            }
            .onAppear {
                if splash == nil { appearance.apply() }
            }
            .environment(\.bannerAdUnitID, adsGate.bannerUnitID)
            .environment(adsGate)
            .environment(adFreeStore)
            .task { await hideSplash() }
            .onChange(of: appearance) { _, newValue in newValue.apply() }
        }
    }

    /// 起動画面はシステムの配色で出る。マークを見せている間はアプリの配色設定を当てず、継ぎ目で色が変わらないようにする。
    private func hideSplash() async {
        guard let shown = splash else { return }
        try? await Task.sleep(for: .seconds(shown.holdSeconds))
        appearance.apply()
        withAnimation(.easeOut(duration: shown.fadeSeconds)) {
            splash = nil
        }
    }
}
