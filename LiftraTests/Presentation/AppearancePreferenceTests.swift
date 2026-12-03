import Foundation
import Testing
import UIKit
@testable import Liftra

struct AppearancePreferenceTests {
    @Test(arguments: [
        (AppearancePreference.system, UIUserInterfaceStyle.unspecified),
        (.light, .light),
        (.dark, .dark),
    ])
    func システムに合わせるときだけ配色を指定しない(preference: AppearancePreference, expected: UIUserInterfaceStyle) {
        #expect(preference.userInterfaceStyle == expected)
    }

    @Test func 保存した値は起動し直しても同じ選択に戻る() throws {
        let suiteName = "AppearancePreferenceTests-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }

        defaults.set(AppearancePreference.dark.rawValue, forKey: AppearancePreference.storageKey)
        let saved = defaults.string(forKey: AppearancePreference.storageKey).flatMap(AppearancePreference.init(rawValue:))

        #expect(saved == .dark)
    }
}
