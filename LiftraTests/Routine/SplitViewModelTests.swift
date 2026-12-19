import Foundation
import Testing
@testable import Liftra

@MainActor
struct SplitViewModelTests {
    private func makeDependencies() throws -> AppDependencies {
        AppDependencies(
            container: try LiftraModelContainer.make(inMemory: true),
            goals: InMemoryTrainingGoalRepository(),
            builtIns: StubBuiltInExerciseSource(exercises: [.benchPress, .squat]),
            languageCode: "ja"
        )
    }

    private func makeViewModel() async throws -> SplitViewModel {
        let dependencies = try makeDependencies()
        _ = try await dependencies.saveRoutine.execute(.fixture(name: "上半身A"))
        _ = try await dependencies.saveRoutine.execute(.fixture(name: "下半身"))
        _ = try await dependencies.saveRoutine.execute(.fixture(name: "上半身B"))
        let viewModel = SplitViewModel(dependencies: dependencies, languageCode: "ja")
        await viewModel.load()
        return viewModel
    }

    @Test func 順番を決めていなくても複製で次のメニューは変わらず複製は最後に出る() async throws {
        let viewModel = try await makeViewModel()
        let upperA = try #require(viewModel.routines.first)
        let next = viewModel.split.nextIndex.map { viewModel.split.rotation[$0].id }

        await viewModel.duplicate(upperA)

        let copyName = "上半身A \(String(localized: "Copy"))"
        #expect(viewModel.routines.map(\.name) == ["上半身A", "下半身", "上半身B", copyName])
        #expect(viewModel.split.nextIndex.map { viewModel.split.rotation[$0].id } == next)
        #expect(viewModel.errorMessage == nil)
    }

    @Test func 消えたメニューを複製しようとするとエラーを出し一覧は変えない() async throws {
        let viewModel = try await makeViewModel()

        await viewModel.duplicate(.fixture(name: "消えたメニュー"))

        #expect(viewModel.errorMessage != nil)
        #expect(viewModel.routines.map(\.name) == ["上半身A", "下半身", "上半身B"])
    }

    @Test func メニューに入った種目を非表示にしても編集画面で引けるが候補には出ない() async throws {
        let dependencies = try makeDependencies()
        _ = try await dependencies.archiveExercise.archive(id: Exercise.benchPress.id)
        let viewModel = SplitViewModel(dependencies: dependencies, languageCode: "ja")
        await viewModel.load()
        let planned = RoutineExercise(
            id: UUID(), exerciseID: Exercise.benchPress.id, setCount: 3,
            targetWeightKg: nil, targetReps: nil, restSeconds: nil, sortOrder: 0
        )

        let editor = viewModel.makeEditor(for: nil)

        #expect(editor.exercise(for: planned)?.id == Exercise.benchPress.id)
        #expect(!editor.catalog.contains { $0.id == Exercise.benchPress.id })
    }

    @Test func 同じメニューを順番に何度も入れて並べ替えられる() async throws {
        let viewModel = try await makeViewModel()
        let lower = try #require(viewModel.routines.first { $0.name == "下半身" })

        await viewModel.addToRotation(lower)
        #expect(viewModel.split.rotation.map(\.name) == ["上半身A", "下半身", "上半身B", "下半身"])

        await viewModel.moveRotation(from: [3], to: 0)
        #expect(viewModel.split.rotation.map(\.name) == ["下半身", "上半身A", "下半身", "上半身B"])
        #expect(viewModel.errorMessage == nil)
    }

    @Test func 長押しで選んだ行が次になり同じメニューの別の行とは区別する() async throws {
        let viewModel = try await makeViewModel()
        let lower = try #require(viewModel.routines.first { $0.name == "下半身" })
        await viewModel.addToRotation(lower)

        await viewModel.chooseNext(at: 3)

        #expect(viewModel.split.nextIndex == 3)
        #expect(viewModel.split.next == lower)
        #expect(viewModel.errorMessage == nil)
    }

    @Test func 回すのがOFFのときは次を選び直さない() async throws {
        let viewModel = try await makeViewModel()
        await viewModel.setRotationEnabled(false)

        await viewModel.chooseNext(at: 2)
        await viewModel.setRotationEnabled(true)

        #expect(viewModel.split.nextIndex == 0)
    }

    @Test func 順番の外の位置を選んでも次は変わらない() async throws {
        let viewModel = try await makeViewModel()

        await viewModel.chooseNext(at: 5)

        #expect(viewModel.split.nextIndex == 0)
        #expect(viewModel.errorMessage == nil)
    }

    @Test func 順番から外してもメニューは残り最後の1つは外せない() async throws {
        let viewModel = try await makeViewModel()

        await viewModel.removeFromRotation(at: [0, 1])
        #expect(viewModel.split.rotation.map(\.name) == ["上半身B"])
        #expect(viewModel.routines.count == 3)

        await viewModel.removeFromRotation(at: [0])
        #expect(viewModel.split.rotation.map(\.name) == ["上半身B"])
    }

    @Test func 並べ替えても枠のIDは引き継がれ行が作り直されない() async throws {
        let viewModel = try await makeViewModel()
        let before = viewModel.slots

        await viewModel.moveRotation(from: [0], to: 3)

        #expect(viewModel.slots.map(\.id) == [before[1].id, before[2].id, before[0].id])
        #expect(viewModel.slots.map(\.routine.name) == ["下半身", "上半身B", "上半身A"])
        #expect(viewModel.isSavingRotation == false)
    }

    @Test func ひな形にすると回す順番もひな形の並びに戻る() async throws {
        let viewModel = try await makeViewModel()
        let lower = try #require(viewModel.routines.first { $0.name == "下半身" })
        await viewModel.addToRotation(lower)

        await viewModel.apply(.pushPullLegs)

        #expect(viewModel.split.rotation.map(\.id) == viewModel.routines.map(\.id))
        #expect(viewModel.slots.count == viewModel.routines.count)
        #expect(viewModel.split.next == viewModel.routines.first)
    }

    @Test func メニューを消すと順番からも外れる() async throws {
        let viewModel = try await makeViewModel()
        let lower = try #require(viewModel.routines.first { $0.name == "下半身" })
        await viewModel.addToRotation(lower)

        await viewModel.delete(at: [1])

        #expect(viewModel.routines.map(\.name) == ["上半身A", "上半身B"])
        #expect(viewModel.split.rotation.map(\.name) == ["上半身A", "上半身B"])
    }

    @Test(arguments: [
        ([], MuscleGroup.other),
        ([.chest], .chest),
        ([.chest, .back], .other),
    ] as [([MuscleGroup], MuscleGroup)])
    func メニュー編集で無い種目をその場で作ると対象部位が1つのときだけその部位になる(
        targets: [MuscleGroup],
        expected: MuscleGroup
    ) async throws {
        var changes = 0
        let viewModel = SplitViewModel(dependencies: try makeDependencies(), languageCode: "ja") { changes += 1 }
        await viewModel.load()
        let editor = viewModel.makeEditor(for: nil)
        for muscle in targets { editor.toggle(muscle) }
        editor.searchText = "ケーブルフライ"
        #expect(editor.canCreateFromSearch)

        let error = await editor.createFromSearchAndAdd()

        #expect(error == nil)
        let created = try #require(editor.catalog.first { $0.displayName(languageCode: "ja") == "ケーブルフライ" })
        #expect(created.muscleGroup == expected)
        #expect(editor.draft.exercises.map(\.exerciseID) == [created.id])
        #expect(changes == 1)
    }

    @Test func メニューに種目を足すとその主な部位が対象部位に入り補助の部位は入らない() async throws {
        let editor = try await makeViewModel().makeEditor(for: nil)
        let row = Exercise(
            id: UUID(),
            masterKey: nil,
            names: ["ja": "ベントオーバーロウ"],
            aliases: [],
            muscleGroup: .back,
            primaryMuscle: .lats,
            secondaryMuscles: [.biceps],
            trackingType: .weightAndReps,
            defaultRestSeconds: nil,
            isCustom: false
        )

        editor.add(row)

        #expect(editor.draft.targetMuscles == [.back])
    }

    @Test func 対象部位に既にある部位の種目を足しても対象部位は変わらない() async throws {
        let editor = try await makeViewModel().makeEditor(for: nil)
        editor.toggle(.quadriceps)
        editor.toggle(.chest)

        editor.add(.benchPress)

        #expect(editor.draft.targetMuscles == [.quadriceps, .chest])
    }

    @Test func 手で外した部位もその部位の種目を新しく足せばまた入る() async throws {
        let editor = try await makeViewModel().makeEditor(for: nil)
        editor.add(.benchPress)
        editor.toggle(.chest)

        editor.add(.pushUp)

        #expect(editor.draft.targetMuscles == [.chest])
    }

    @Test func 種目を外しても対象部位は残る() async throws {
        let editor = try await makeViewModel().makeEditor(for: nil)
        editor.add(.benchPress)

        editor.removeExercises(at: [0])

        #expect(editor.draft.exercises.isEmpty)
        #expect(editor.draft.targetMuscles == [.chest])
    }

    @Test func 部位がその他の種目を足しても対象部位には入れない() async throws {
        let editor = try await makeViewModel().makeEditor(for: nil)

        editor.add(.fixture(ja: "ファーマーズウォーク", muscleGroup: .other))

        #expect(editor.draft.targetMuscles.isEmpty)
    }

    @Test func 自動で入った対象部位は保存して開き直しても残る() async throws {
        let viewModel = try await makeViewModel()
        let editor = viewModel.makeEditor(for: nil)
        editor.draft.name = "胸の日"
        editor.add(.benchPress)

        await editor.save()
        await viewModel.load()

        let saved = try #require(viewModel.routines.first { $0.name == "胸の日" })
        #expect(viewModel.makeEditor(for: saved).draft.targetMuscles == [.chest])
    }

    @Test(arguments: ["", "   "])
    func 空の検索では作る候補を出さない(query: String) async throws {
        let editor = try await makeViewModel().makeEditor(for: nil)

        editor.searchText = query

        #expect(!editor.canCreateFromSearch)
    }

    @Test func 既にある種目名では前後に空白があっても作る候補を出さない() async throws {
        let viewModel = try await makeViewModel()
        let editor = viewModel.makeEditor(for: nil)

        editor.searchText = " \(Exercise.squat.displayName(languageCode: "ja")) "

        #expect(!editor.canCreateFromSearch)
    }

    @Test func 種目一覧で作った種目も変更として知らせる() async throws {
        var changes = 0
        let viewModel = SplitViewModel(dependencies: try makeDependencies(), languageCode: "ja") { changes += 1 }

        let error = await viewModel.library.create(name: "ケーブルフライ", targets: [MuscleTarget(muscle: .midChest, emphasis: .high)])

        #expect(error == nil)
        #expect(changes == 1)
    }
}
