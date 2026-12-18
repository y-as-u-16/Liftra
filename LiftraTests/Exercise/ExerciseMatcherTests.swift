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

    @Test(arguments: ["ベンチニーレイズ", "Bench Knee Raise", "ニーレイズ", "ニーアップ", "Seated Knee Raise", "knee"])
    func 膝を引く腹筋の検索でレッグレイズと取り違えない(query: String) throws {
        let bundled = try BundledExerciseCatalog().load()

        let keys = ExerciseMatcher.search(bundled, query: query).map(\.masterKey)

        #expect(keys.first == "bench_knee_raise")
        #expect(!keys.contains("hanging_leg_raise"))
    }

    @Test(arguments: ["レッグレイズ", "Leg Raise"])
    func レッグレイズの検索にベンチニーレイズを混ぜない(query: String) throws {
        let bundled = try BundledExerciseCatalog().load()

        let keys = ExerciseMatcher.search(bundled, query: query).map(\.masterKey)

        #expect(keys.first == "hanging_leg_raise")
        #expect(!keys.contains("bench_knee_raise"))
    }

    @Test func 表記揺れを無視して同名を検出する() {
        #expect(ExerciseMatcher.exactMatch(in: catalog, name: "すくわっと") == .squat)
        #expect(ExerciseMatcher.exactMatch(in: catalog, name: "スクワット2") == nil)
    }
}
