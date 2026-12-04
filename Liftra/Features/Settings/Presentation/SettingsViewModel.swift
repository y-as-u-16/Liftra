import Foundation
import Observation

@MainActor
@Observable
final class SettingsViewModel: Identifiable {
    private(set) var isRestTimerEnabled = RestTimerSetting.isEnabledByDefault
    @ObservationIgnored private var hasChangedRestTimer = false

    private let dependencies: AppDependencies

    init(dependencies: AppDependencies) {
        self.dependencies = dependencies
    }

    func load() async {
        let saved = await dependencies.getRestTimerEnabled.execute()
        // 読み込みの途中で切り替えられたら、そちらを優先して古い値で戻さない。
        guard !hasChangedRestTimer else { return }
        isRestTimerEnabled = saved
    }

    func setRestTimerEnabled(_ isEnabled: Bool) async {
        hasChangedRestTimer = true
        isRestTimerEnabled = isEnabled
        await dependencies.setRestTimerEnabled.execute(isEnabled)
    }
}
