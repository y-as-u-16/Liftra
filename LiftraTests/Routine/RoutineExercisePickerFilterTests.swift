import Foundation
import Testing
@testable import Liftra

@MainActor
struct RoutineExercisePickerFilterTests {
    /// 主部位は上腕三頭筋で、胸は補助。胸の日の候補には入るが、チップでは三頭筋として扱う。
    private static let dips = Exercise(
        id: UUID(), masterKey: nil, names: ["ja": "ディップス"], aliases: [],
        muscleGroup: .triceps, secondaryMuscles: [.midChest], isCustom: false
    )

    // 部位の並べ替えを確かめるため、わざと部位の順に並べない。
    private let catalog: [Exercise] = [.squat, .pullUp, .benchPress, .pushUp, .deadlift]

    private func makeViewModel(muscles: [MuscleGroup], catalog: [Exercise]? = nil) throws -> RoutineEditorViewModel {
        let catalog = catalog ?? self.catalog
        let dependencies = AppDependencies(
            container: try LiftraModelContainer.make(inMemory: true),
            goals: InMemoryTrainingGoalRepository(),
            builtIns: StubBuiltInExerciseSource(exercises: catalog),
            languageCode: "ja"
        )
        return RoutineEditorViewModel(
            routine: .fixture(muscles: muscles, exercises: []),
            catalog: catalog,
            dependencies: dependencies,
            languageCode: "ja"
        )
    }

    @Test func 対象部位が無いときは全種目の部位を部位の順にチップにし選んだ部位だけに絞る() throws {
        let viewModel = try makeViewModel(muscles: [])

        #expect(viewModel.pickerContent.options == [
            .region(.upper), .region(.lower), .group(.chest), .group(.back), .group(.quadriceps),
        ])
        viewModel.exerciseFilter = .group(.back)

        #expect(viewModel.pickerContent.exercises.map(\.id) == [Exercise.pullUp.id, Exercise.deadlift.id])
    }

    @Test func 上半身を選ぶと上半身の種目だけが元の並びのまま残る() throws {
        let viewModel = try makeViewModel(muscles: [])

        viewModel.exerciseFilter = .region(.upper)

        #expect(viewModel.pickerContent.exercises.map(\.id) == [
            Exercise.pullUp.id, Exercise.benchPress.id, Exercise.pushUp.id, Exercise.deadlift.id,
        ])
    }

    @Test func 対象部位で絞った候補の中から下半身だけを出せる() throws {
        let viewModel = try makeViewModel(muscles: [.chest, .quadriceps])

        viewModel.exerciseFilter = .region(.lower)

        #expect(viewModel.pickerContent.exercises.map(\.id) == [Exercise.squat.id])
    }

    @Test func 対象部位の種目が1部位だけならチップは出さない() throws {
        let viewModel = try makeViewModel(muscles: [.chest])

        let content = viewModel.pickerContent

        #expect(content.options.isEmpty)
        #expect(content.exercises.map(\.id) == [Exercise.benchPress.id, Exercise.pushUp.id])
    }

    @Test func 補助部位で対象に入った種目は主部位のチップで絞られる() throws {
        let viewModel = try makeViewModel(muscles: [.chest], catalog: [.benchPress, Self.dips, .squat])

        #expect(viewModel.pickerContent.options == [.group(.chest), .group(.triceps)])
        viewModel.exerciseFilter = .group(.triceps)

        #expect(viewModel.pickerContent.exercises.map(\.id) == [Self.dips.id])
    }

    @Test func すべて表示を切ると対象外になったチップは外れ戻しても復活しない() throws {
        let viewModel = try makeViewModel(muscles: [.chest])
        viewModel.showsAllExercises = true
        viewModel.exerciseFilter = .region(.lower)
        #expect(viewModel.pickerContent.exercises.map(\.id) == [Exercise.squat.id])

        viewModel.showsAllExercises = false
        #expect(viewModel.exerciseFilter == nil)
        #expect(viewModel.pickerContent.exercises.map(\.id) == [Exercise.benchPress.id, Exercise.pushUp.id])

        viewModel.showsAllExercises = true
        #expect(viewModel.pickerContent.activeFilter == nil)
        #expect(viewModel.pickerContent.exercises.count == catalog.count)
    }

    @Test func すべて表示を入れても選んだチップが残る部位なら絞り込みを保つ() throws {
        let viewModel = try makeViewModel(muscles: [.chest, .back])
        viewModel.exerciseFilter = .group(.back)

        viewModel.showsAllExercises = true

        #expect(viewModel.pickerContent.activeFilter == .group(.back))
        #expect(viewModel.pickerContent.exercises.map(\.id) == [Exercise.pullUp.id, Exercise.deadlift.id])
    }

    @Test func 検索し直すと検索結果に残る部位のチップでもすべてに戻る() throws {
        let viewModel = try makeViewModel(muscles: [])
        viewModel.searchText = "u"
        viewModel.exerciseFilter = .group(.back)

        viewModel.searchText = "ll"

        #expect(viewModel.exerciseFilter == nil)
        #expect(viewModel.pickerContent.options.contains(.group(.back)))
        #expect(viewModel.pickerContent.activeFilter == nil)
    }

    @Test func 同じ検索文字を入れ直してもチップは保つ() throws {
        let viewModel = try makeViewModel(muscles: [])
        viewModel.exerciseFilter = .group(.back)

        viewModel.searchText = ""

        #expect(viewModel.exerciseFilter == .group(.back))
    }

    @Test func 検索してからチップを選ぶと検索結果をさらに絞る() throws {
        let viewModel = try makeViewModel(muscles: [.chest])
        viewModel.searchText = "u"
        let searched = viewModel.pickerContent.exercises
        try #require(Set(searched.map(\.muscleGroup)).count > 1)

        viewModel.exerciseFilter = .region(.lower)

        #expect(viewModel.pickerContent.exercises.map(\.id) == searched.filter { $0.muscleGroup == .quadriceps }.map(\.id))
        #expect(!viewModel.pickerContent.exercises.isEmpty)
    }
}
