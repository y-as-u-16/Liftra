import Foundation
import Testing
@testable import Liftra

struct MessagesTests {
    private func render(_ resource: LocalizedStringResource, language: String) -> String {
        var resource = resource
        resource.locale = Locale(identifier: language)
        return String(localized: resource)
    }

    @Test func 記録の応答が日本語と英語で組み立てられる() {
        let set = WorkoutSet.fixture(weightKg: 72.5, reps: 4)

        #expect(render(SetMessages.logged(set), language: "ja") == "ベンチプレス 72.5kg × 4回を記録しました。")
        #expect(render(SetMessages.logged(set), language: "en") == "Logged ベンチプレス: 72.5 kg × 4 reps.")
    }

    @Test func 整数の重量は小数点を付けない() {
        #expect(SetMessages.weightText(75) == "75")
        #expect(SetMessages.weightText(1000) == "1000")
    }

    @Test func Domainのエラーは利用者向けの文言に変換される() {
        let message = ErrorMessages.message(for: WorkoutError.noPreviousSet)

        #expect(render(message, language: "ja") == "まだ記録がありません。先に種目名を付けて記録してください。")
    }

    @Test func 想定外のエラーは内部の文言を出さない() {
        struct InternalError: Error {}

        let message = ErrorMessages.message(for: InternalError())

        #expect(render(message, language: "ja") == "うまくいきませんでした。もう一度お試しください。")
    }
}
