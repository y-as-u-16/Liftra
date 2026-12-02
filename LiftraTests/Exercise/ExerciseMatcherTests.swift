import Testing
@testable import Liftra

struct ExerciseMatcherTests {
    private let catalog: [Exercise] = [
        .benchPress,
        .squat,
        .fixture(ja: "インクラインダンベルプレス", en: "Incline Dumbbell Press", aliases: ["インクライン"]),
    ]

    @Test(arguments: ["ベンチプレス", "Barbell Bench Press", "ベンチ", "bench press", "BENCH"])
    func 正式名とエイリアスのどちらでも見つかる(query: String) {
        let results = ExerciseMatcher.search(catalog, query: query)

        #expect(results.first == .benchPress)
    }

    @Test(arguments: ["べんちぷれす", "ﾍﾞﾝﾁﾌﾟﾚｽ", "ベンチ プレス", "Ｂｅｎｃｈ"])
    func ひらがなや半角や空白の揺れを吸収する(query: String) {
        let results = ExerciseMatcher.search(catalog, query: query)

        #expect(results.first == .benchPress)
    }

    @Test func 完全一致を前方一致や部分一致より先に並べる() {
        let partial = Exercise.fixture(ja: "スミスインクラインプレス")
        let prefix = Exercise.fixture(ja: "インクラインベンチプレス")
        let exact = Exercise.fixture(ja: "インクラインダンベルプレス", aliases: ["インクライン"])

        let results = ExerciseMatcher.search([partial, prefix, exact], query: "インクライン")

        #expect(results == [exact, prefix, partial])
    }

    @Test(arguments: ["", "   ", "デッドリフト"])
    func 該当しなければ空を返す(query: String) {
        #expect(ExerciseMatcher.search(catalog, query: query).isEmpty)
    }

    @Test func 表記揺れを無視して同名を検出する() {
        #expect(ExerciseMatcher.exactMatch(in: catalog, name: "すくわっと") == .squat)
        #expect(ExerciseMatcher.exactMatch(in: catalog, name: "スクワット2") == nil)
    }
}
