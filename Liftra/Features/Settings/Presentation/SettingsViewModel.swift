import Foundation
import Observation

@MainActor
@Observable
final class SettingsViewModel: Identifiable {
    private(set) var isRestTimerEnabled = RestTimerSetting.isEnabledByDefault

    private let dependencies: AppDependencies

    init(dependencies: AppDependencies) {
        self.dependencies = dependencies
    }

    func load() async {
        isRestTimerEnabled = await dependencies.getRestTimerEnabled.execute()
    }

    func setRestTimerEnabled(_ isEnabled: Bool) async {
        isRestTimerEnabled = isEnabled
        await dependencies.setRestTimerEnabled.execute(isEnabled)
    }
}
