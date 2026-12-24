import Foundation
import Testing
@testable import Liftra

/// 分割法とメニューを AI に渡す文章（Issue #130）。
struct RoutineTextFormatterTests {
    private func formatter(
        exercises: [Exercise] = [.benchPress, .squat],
        includesDefaultRest: Bool = false,
        language: String = "ja"
    ) -> RoutineTextFormatter {
        RoutineTextFormatter(exercises: exercises, includesDefaultRest: includesDefaultRest, locale: Locale(identifier: language))
    }

    private func planned(
        _ exercise: Exercise = .benchPress,
        sets: Int = 3,
        reps: Int? = nil,
        weight: Double? = nil,
        rest: Int? = nil
    ) -> RoutineExercise {
        RoutineExercise(
            id: UUID(), exerciseID: exercise.id, setCount: sets,
            targetWeightKg: weight, targetReps: reps, restSeconds: rest, sortOrder: 0
        )
    }

    private func routine(name: String = "胸の日", muscles: [MuscleGroup] = [.chest], _ exercises: [RoutineExercise]) -> Routine {
        Routine(id: UUID(), name: name, targetMuscles: muscles, exercises: exercises, sortOrder: 0)
    }

    private func lastLine(_ text: String) -> String? {
        text.split(separator: "\n").last.map(String.init)
    }

    @Test func 分割法は回す順番と次の日とメニューの中身を書く() {
        let chest = Routine.fixture(name: "胸の日")
        let legs = Routine.fixture(name: "脚の日", muscles: [.quadriceps], exercises: [(.squat, 4)], sortOrder: 1)
        let split = Split(routines: [chest, legs], rotation: [chest, legs, chest], isRotationEnabled: true, nextIndex: 1)

        #expect(formatter().text(for: split) == """
        私の筋トレの分割法です。

        回す順番（3日で1周、次は2日目）
        1. 胸の日
        2. 脚の日
        3. 胸の日

        【胸の日】 胸
        1. ベンチプレス：3 セット × 8 回

        【脚の日】 大腿四頭筋
        1. スクワット：4 セット × 8 回
        """)
    }

    @Test func 英語でも同じ内容を英語だけで書く() {
        let chest = Routine.fixture(name: "Chest")
        let split = Split(routines: [chest], rotation: [chest], isRotationEnabled: true, nextIndex: 0)

        #expect(formatter(includesDefaultRest: true, language: "en").text(for: split) == """
        My workout split:

        Rotation (1-day cycle, next: day 1)
        1. Chest

        [Chest] Chest
        1. Barbell Bench Press: 3 sets × 8 reps, rest 3:00
        """)
    }

    @Test func 対象の部位が2つ以上なら区切って並べる() {
        let text = formatter().text(for: routine(muscles: [.chest, .triceps], [planned()]))

        #expect(text.contains("【胸の日】 胸 · 上腕三頭筋"))
    }

    @Test func 英語では1のときに単数形で書く() {
        let text = formatter(language: "en").text(for: routine([planned(sets: 1, reps: 1)]))

        #expect(lastLine(text) == "1. Barbell Bench Press: 1 set × 1 rep")
    }

    @Test func 次の日が分からないときは次を書かない() {
        let chest = Routine.fixture()
        let split = Split(routines: [chest], rotation: [chest], isRotationEnabled: true, nextIndex: nil)

        let text = formatter().text(for: split)

        #expect(text.contains("回す順番（1日で1周）\n"))
        #expect(!text.contains("次は"))
    }

    @Test func 回さない設定なら順番を書かずそのことを伝える() {
        let chest = Routine.fixture(name: "胸の日")
        let legs = Routine.fixture(name: "脚の日")
        let split = Split(routines: [chest, legs], rotation: [chest], isRotationEnabled: false, nextIndex: 0)

        let text = formatter().text(for: split)

        #expect(text.contains("メニューを回す順番は決めていません。"))
        #expect(!text.contains("日で1周"))
        #expect(!text.contains("回す順番には入れていません"))
    }

    @Test func 回す順番に入っていないメニューにはその旨を添える() {
        let chest = Routine.fixture(name: "胸の日")
        let spare = Routine.fixture(name: "腕の日")
        let split = Split(routines: [chest, spare], rotation: [chest], isRotationEnabled: true, nextIndex: 0)

        let text = formatter().text(for: split)

        #expect(text.contains("【腕の日】 胸\n（回す順番には入れていません）\n1."))
        #expect(text.contains("【胸の日】 胸\n1."))
    }

    @Test func メニュー1つは順番を書かず中身だけを書く() {
        #expect(formatter().text(for: Routine.fixture()) == """
        私の筋トレメニューです。

        【胸の日】 胸
        1. ベンチプレス：3 セット × 8 回
        """)
    }

    @Test func 種目も部位も名前も無いメニューでも読める文章になる() {
        #expect(formatter().text(for: routine(name: " ", muscles: [], [])) == """
        私の筋トレメニューです。

        【新しいメニュー】
        種目は未登録です。
        """)
    }

    @Test func 回数の目標が無ければセット数だけを書く() {
        #expect(lastLine(formatter().text(for: routine([planned()]))) == "1. ベンチプレス：3 セット")
    }

    @Test func 目標の重量があれば添え0なら書かない() {
        #expect(lastLine(formatter().text(for: routine([planned(reps: 8, weight: 62.5)]))) == "1. ベンチプレス：3 セット × 8 回 (62.5 kg)")
        #expect(lastLine(formatter().text(for: routine([planned(reps: 8, weight: 0)]))) == "1. ベンチプレス：3 セット × 8 回")
    }

    @Test func 自分で決めた休憩はタイマーを使わなくても書く() {
        #expect(lastLine(formatter().text(for: routine([planned(rest: 90)]))) == "1. ベンチプレス：3 セット、休憩 1:30")
    }

    @Test func 既定の休憩はタイマーを使う人にだけ書く() {
        let squat = routine([planned(.squat)])

        #expect(lastLine(formatter(includesDefaultRest: true).text(for: squat)) == "1. スクワット：3 セット、休憩 4:00")
        #expect(lastLine(formatter(includesDefaultRest: false).text(for: squat)) == "1. スクワット：3 セット")
    }

    @Test func 引けない種目があっても空の名前にしない() {
        #expect(lastLine(formatter(exercises: []).text(for: routine([planned()]))) == "1. 不明な種目：3 セット")
    }

    @Test func 種目名に記号が入っていてもそのまま書く() {
        let custom = Exercise.fixture(ja: "100% %@ プレス")

        #expect(lastLine(formatter(exercises: [custom]).text(for: routine([planned(custom)]))) == "1. 100% %@ プレス：3 セット")
    }
}

@MainActor
struct CopyMenuViewModelTests {
    private final class Pasteboard {
        var text: String?
    }

    private func makeDependencies() throws -> AppDependencies {
        AppDependencies(
            container: try LiftraModelContainer.make(inMemory: true),
            goals: InMemoryTrainingGoalRepository(),
            builtIns: StubBuiltInExerciseSource(exercises: [.benchPress, .squat]),
            languageCode: "ja"
        )
    }

    @Test func 分割法をコピーすると文章が入り知らせが出る() async throws {
        let dependencies = try makeDependencies()
        _ = try await dependencies.saveRoutine.execute(.fixture(name: "胸の日"))
        let pasteboard = Pasteboard()
        let viewModel = SplitViewModel(dependencies: dependencies, languageCode: "ja", copyToPasteboard: { pasteboard.text = $0 })
        await viewModel.load()

        await viewModel.copySplit()

        let text = try #require(pasteboard.text)
        #expect(text.contains("回す順番（1日で1周、次は1日目）"))
        #expect(text.contains("1. ベンチプレス：3 セット × 8 回"))
        #expect(!text.contains("休憩"))
        #expect(viewModel.toast?.message.key == "Split copied")
    }

    @Test func 休憩タイマーをオンにしたあとのコピーには既定の休憩が入る() async throws {
        let dependencies = try makeDependencies()
        _ = try await dependencies.saveRoutine.execute(.fixture())
        let pasteboard = Pasteboard()
        let viewModel = SplitViewModel(dependencies: dependencies, languageCode: "ja", copyToPasteboard: { pasteboard.text = $0 })
        await viewModel.load()
        await dependencies.setRestTimerEnabled.execute(true)

        await viewModel.copyMenu(try #require(viewModel.routines.first))

        #expect(pasteboard.text?.contains("休憩 3:00") == true)
        #expect(viewModel.toast?.message.key == "Menu copied")
    }

    @Test func 非表示にした種目も名前つきでコピーする() async throws {
        let dependencies = try makeDependencies()
        _ = try await dependencies.saveRoutine.execute(.fixture())
        _ = try await dependencies.archiveExercise.archive(id: Exercise.benchPress.id)
        let pasteboard = Pasteboard()
        let viewModel = SplitViewModel(dependencies: dependencies, languageCode: "ja", copyToPasteboard: { pasteboard.text = $0 })
        await viewModel.load()

        await viewModel.copyMenu(try #require(viewModel.routines.first))

        #expect(pasteboard.text?.contains("ベンチプレス") == true)
    }

    @Test func 編集画面でも非表示にした種目を名前つきでコピーする() async throws {
        let dependencies = try makeDependencies()
        _ = try await dependencies.saveRoutine.execute(.fixture())
        _ = try await dependencies.archiveExercise.archive(id: Exercise.benchPress.id)
        let pasteboard = Pasteboard()
        let viewModel = SplitViewModel(dependencies: dependencies, languageCode: "ja", copyToPasteboard: { pasteboard.text = $0 })
        await viewModel.load()

        await viewModel.makeEditor(for: viewModel.routines.first).copyMenu()

        #expect(pasteboard.text?.contains("ベンチプレス") == true)
    }

    @Test func 編集画面では保存前の内容をコピーし保存はしない() async throws {
        let dependencies = try makeDependencies()
        _ = try await dependencies.saveRoutine.execute(.fixture(name: "胸の日"))
        let pasteboard = Pasteboard()
        let viewModel = SplitViewModel(dependencies: dependencies, languageCode: "ja", copyToPasteboard: { pasteboard.text = $0 })
        await viewModel.load()
        let editor = viewModel.makeEditor(for: viewModel.routines.first)
        editor.draft.name = "変えた名前"

        await editor.copyMenu()

        #expect(pasteboard.text?.contains("【変えた名前】") == true)
        #expect(editor.toast?.message.key == "Menu copied")
        #expect(!editor.isSaved)
        #expect(try await dependencies.getRoutines.execute().map(\.name) == ["胸の日"])
    }
}
