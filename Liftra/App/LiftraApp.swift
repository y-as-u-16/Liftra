import AppIntents
import SwiftUI

@main
struct LiftraApp: App {
    private let provider: DependencyProvider
    private let isDemo: Bool

    init() {
        #if DEBUG
        let demo = DemoData.provider(forLaunchScenario: UserDefaults.standard.string(forKey: DemoData.launchKey))
        let provider = demo ?? DependencyProvider.live()
        isDemo = demo != nil
        #else
        let provider = DependencyProvider.live()
        isDemo = false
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
            switch provider.result {
            case .success(let dependencies):
                RootView(dependencies: dependencies, requestsNotificationPermission: !isDemo) {
                    LiftraShortcuts.updateAppShortcutParameters()
                }
                .tint(.accentColor)
            case .failure:
                StoreUnavailableView()
            }
        }
    }
}
