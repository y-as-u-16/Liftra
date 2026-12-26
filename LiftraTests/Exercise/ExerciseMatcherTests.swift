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

    @Test(arguments: [
        "チェストサポーテッドロウ", "チェストサポーテッドロー", "インクラインダンベルロウ", "インクラインダンベルロー",
        "Chest-Supported Dumbbell Row", "Chest-Supported Row", "Incline Dumbbell Row",
    ])
    func 胸を支えるロウの検索でインクラインプレスやワンハンドローと取り違えない(query: String) throws {
        let bundled = try BundledExerciseCatalog().load()

        let keys = ExerciseMatcher.search(bundled, query: query).map(\.masterKey)

        #expect(keys.first == "chest_supported_dumbbell_row")
        #expect(!keys.contains("incline_dumbbell_press"))
        #expect(!keys.contains("one_arm_dumbbell_row"))
    }

    @Test(arguments: [
        "インクラインベンチプレス", "インクラインベンチ", "バーベルインクラインベンチプレス", "Incline Bench Press", "Incline Barbell Bench Press",
    ])
    func インクラインベンチプレスの検索でダンベルプレスと取り違えない(query: String) throws {
        let bundled = try BundledExerciseCatalog().load()

        let keys = ExerciseMatcher.search(bundled, query: query).map(\.masterKey)

        #expect(keys.first == "incline_bench_press")
        #expect(!keys.contains("incline_dumbbell_press"))
    }

    @Test(arguments: ["インクライン", "インクラインプレス", "Incline Press"])
    func 種目を絞れない呼び方では今までどおりダンベルプレスが先に出る(query: String) throws {
        let bundled = try BundledExerciseCatalog().load()

        #expect(ExerciseMatcher.search(bundled, query: query).first?.masterKey == "incline_dumbbell_press")
    }

    @Test func インクラインベンチプレスは上部の胸を主に使うバーベル種目として入る() throws {
        let press = try #require(try BundledExerciseCatalog().load().first { $0.masterKey == "incline_bench_press" })

        #expect(press.primaryMuscle == .upperChest)
        #expect(press.secondaryMuscles == [.midChest, .frontDelts, .triceps])
        #expect(press.equipment == .barbell)
        #expect(press.trackingType == .weightAndReps)
    }

    @Test func チェストサポーテッドロウは腰を使わない背中の種目として入る() throws {
        let row = try #require(try BundledExerciseCatalog().load().first { $0.masterKey == "chest_supported_dumbbell_row" })

        #expect(row.mainGroup == .back)
        #expect(row.primaryMuscle == .lats)
        #expect(row.secondaryMuscles == [.traps, .rearDelts, .biceps])
        #expect(row.equipment == .dumbbell)
        #expect(row.trackingType == .weightAndReps)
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
