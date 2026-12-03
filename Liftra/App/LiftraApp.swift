import AppIntents
import SwiftUI

@main
struct LiftraApp: App {
    private let provider: DependencyProvider
    @AppStorage(AppearancePreference.storageKey) private var appearance = AppearancePreference.system

    init() {
        #if DEBUG
        let provider = DemoData.provider(forLaunchScenario: UserDefaults.standard.string(forKey: DemoData.launchKey))
            ?? DependencyProvider.live()
        #else
        let provider = DependencyProvider.live()
        #endif
        self.provider = provider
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
                    RootView(dependencies: dependencies) {
                        LiftraShortcuts.updateAppShortcutParameters()
                    }
                    .tint(Color.liftraInk)
                case .failure:
                    StoreUnavailableView()
                }
            }
            .onAppear { appearance.apply() }
            .onChange(of: appearance) { _, newValue in newValue.apply() }
        }
    }
}
