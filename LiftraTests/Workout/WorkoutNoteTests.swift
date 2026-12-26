import Foundation
import Testing
@testable import Liftra

/// 記録画面で書く、種目ごとの今日のメモ（Issue #134）。
struct WorkoutNoteTests {
    private static let date = FixedClock.date

    private func noted(_ text: String, in workout: Workout) throws -> Workout {
        try workout.applying(.setExerciseNote(workoutExerciseID: workout.exercises[0].id, text: text), at: Self.date)
    }

    @Test func 前後の空白を落として保存し改行は残す() throws {
        let workout = try noted("  肘が開いた\n次は 2.5kg 上げる \n", in: .fixture())

        #expect(workout.exercises[0].note == "肘が開いた\n次は 2.5kg 上げる")
    }

    @Test(arguments: ["", "  \n "])
    func 空にするとメモを消す(text: String) throws {
        let workout = try noted(text, in: noted("メモ", in: .fixture()))

        #expect(workout.exercises[0].note == nil)
    }

    @Test func 長すぎるメモは上限で切る() throws {
        let workout = try noted(String(repeating: "あ", count: 250), in: .fixture())

        #expect(workout.exercises[0].note?.count == Exercise.maxNoteLength)
    }

    @Test func 上限を超えて連結されたメモは直しても後ろを失わない() throws {
        var original = Workout.fixture()
        original.exercises[0].note = String(repeating: "あ", count: 300)

        let workout = try noted(String(repeating: "い", count: 300), in: original)

        #expect(workout.exercises[0].note?.count == 300)
    }

    @Test func ほかの種目とセットは変えない() throws {
        let original = Workout.fixture(plan: [(.benchPress, [(75, 4)]), (.squat, [(100, 5)])])

        let workout = try noted("メモ", in: original)

        #expect(workout.exercises[0].sets == original.exercises[0].sets)
        #expect(workout.exercises[1] == original.exercises[1])
    }

    @Test func 無い種目と終えたトレーニングには書けない() {
        #expect(throws: WorkoutError.exerciseNotFound) {
            try Workout.fixture().applying(.setExerciseNote(workoutExerciseID: UUID(), text: "メモ"), at: Self.date)
        }
        #expect(throws: WorkoutError.noActiveWorkout) { try noted("メモ", in: .fixture(finished: true)) }
    }

    @Test func 終えてから続きに戻ってもメモが残る() throws {
        let finished = try noted("メモ", in: .fixture()).finished(at: Self.date.addingTimeInterval(600))

        #expect(finished.exercises[0].note == "メモ")
        #expect(try finished.resumed(at: Self.date.addingTimeInterval(700)).exercises[0].note == "メモ")
    }

    @Test func 前回の記録はその回のメモを持つ() throws {
        let workout = try noted("前回のメモ", in: .fixture())

        #expect(PreviousRecord(workout: workout, exerciseID: Exercise.benchPress.id)?.note == "前回のメモ")
        #expect(PreviousRecord(workout: .fixture(), exerciseID: Exercise.benchPress.id)?.note == nil)
    }

    @Test func 完了したセットの無い種目のメモは終えると消えると分かる() throws {
        let workout = try noted("メモ", in: .fixture())
        #expect(!workout.losesNotesOnFinish)

        let unchecked = try workout.applying(.uncompleteSet(setID: workout.exercises[0].sets[0].id), at: Self.date)

        #expect(unchecked.losesNotesOnFinish)
    }

    @Test func 共有画像の中身にメモを入れない() throws {
        let workout = try noted("見せたくないメモ", in: .fixture()).finished(at: Self.date.addingTimeInterval(600))

        let share = WorkoutShare(workout: workout, history: [], exercises: [.benchPress])

        #expect(!String(describing: share).contains("見せたくないメモ"))
    }
}

@MainActor
struct WorkoutNoteViewModelTests {
    private func makeDependencies() throws -> AppDependencies {
        AppDependencies(
            container: try LiftraModelContainer.make(inMemory: true),
            goals: InMemoryTrainingGoalRepository(),
            builtIns: StubBuiltInExerciseSource(exercises: [.squat, .benchPress]),
            languageCode: "ja",
            defaultWorkoutName: "トレーニング",
            now: SteppingClock().now
        )
    }

    private func makeViewModel(_ dependencies: AppDependencies) async throws -> (ActiveWorkoutViewModel, WorkoutExercise) {
        _ = try await dependencies.logSet.execute(exerciseID: Exercise.squat.id, input: .fixture())
        let viewModel = ActiveWorkoutViewModel(dependencies: dependencies, languageCode: "ja")
        await viewModel.load()
        return (viewModel, try #require(viewModel.exercises.first))
    }

    @Test func 書いて離れると保存され開き直しても残る() async throws {
        let dependencies = try makeDependencies()
        let (viewModel, exercise) = try await makeViewModel(dependencies)

        viewModel.beginNote(for: exercise)
        viewModel.changeNote("腰が浮いた", for: exercise.id)
        #expect(await viewModel.saveNote(for: exercise.id))

        #expect(viewModel.noteDrafts.isEmpty)
        #expect(viewModel.exercises.first?.note == "腰が浮いた")
        let reopened = ActiveWorkoutViewModel(dependencies: dependencies, languageCode: "ja")
        await reopened.load()
        #expect(reopened.exercises.first?.note == "腰が浮いた")
    }

    @Test func 何も書かずに離れたら欄を閉じる() async throws {
        let (viewModel, exercise) = try await makeViewModel(makeDependencies())

        viewModel.beginNote(for: exercise)
        #expect(await viewModel.saveNote(for: exercise.id))

        #expect(viewModel.noteDrafts.isEmpty)
        #expect(viewModel.exercises.first?.note == nil)
    }

    @Test func 書いている途中の読み直しで文字を消さず裏に回ったら保存して書き続けられる() async throws {
        let dependencies = try makeDependencies()
        let (viewModel, exercise) = try await makeViewModel(dependencies)
        viewModel.beginNote(for: exercise)
        viewModel.changeNote("途中", for: exercise.id)

        await viewModel.reloadWorkout()
        #expect(viewModel.noteDrafts[exercise.id] == "途中")
        #expect(await viewModel.saveNoteDrafts(endsEditing: false))

        #expect(viewModel.noteDrafts[exercise.id] == "途中")
        #expect(try await dependencies.getActiveWorkout.execute()?.exercises.first?.note == "途中")
    }

    // yield で保存中を待つと、遅い CI では保存が先に終わって見逃す。Task.immediate（iOS 26 以降）は最初の中断まで同期で進む。
    @available(iOS 26.0, *)
    @Test func ほかの保存と重なってもメモを捨てない() async throws {
        let (viewModel, exercise) = try await makeViewModel(makeDependencies())
        viewModel.beginNote(for: exercise)
        viewModel.changeNote("重なった", for: exercise.id)

        let adding = Task.immediate { await viewModel.addSet(to: exercise) }
        try #require(viewModel.isBusy)
        #expect(await viewModel.saveNote(for: exercise.id))
        await adding.value

        #expect(viewModel.exercises.first?.note == "重なった")
        #expect(viewModel.exercises.first?.sets.count == 2)
    }

    @Test func 書きかけのメモを保存してから終える() async throws {
        let dependencies = try makeDependencies()
        let (viewModel, exercise) = try await makeViewModel(dependencies)
        viewModel.beginNote(for: exercise)
        viewModel.changeNote("最後のメモ", for: exercise.id)

        #expect(await viewModel.saveNoteDrafts())
        await viewModel.finish()

        #expect(try await dependencies.getRecentWorkouts.execute(limit: 1).first?.exercises.first?.note == "最後のメモ")
    }

    @Test func 保存できなければ書いた文字を残して知らせる() async throws {
        let dependencies = try makeDependencies()
        let (viewModel, exercise) = try await makeViewModel(dependencies)
        viewModel.beginNote(for: exercise)
        viewModel.changeNote("残したい", for: exercise.id)
        try await dependencies.discardWorkout.execute()

        #expect(await viewModel.saveNote(for: exercise.id) == false)

        #expect(viewModel.noteDrafts[exercise.id] == "残したい")
        #expect(viewModel.errorMessage != nil)
    }

    @Test func 消した種目の書きかけは残さない() async throws {
        let (viewModel, exercise) = try await makeViewModel(makeDependencies())
        viewModel.beginNote(for: exercise)
        viewModel.changeNote("メモ", for: exercise.id)

        await viewModel.remove(exercise)

        #expect(await viewModel.saveNoteDrafts())
        #expect(viewModel.noteDrafts.isEmpty)
    }

    @Test func メモを消せる() async throws {
        let (viewModel, exercise) = try await makeViewModel(makeDependencies())
        viewModel.beginNote(for: exercise)
        viewModel.changeNote("メモ", for: exercise.id)
        await viewModel.saveNote(for: exercise.id)

        await viewModel.deleteNote(for: exercise.id)

        #expect(viewModel.exercises.first?.note == nil)
    }

    @Test func 前回のメモは直前の回だけから出し今日のメモには写さない() async throws {
        let dependencies = try makeDependencies()
        let (first, exercise) = try await makeViewModel(dependencies)
        first.beginNote(for: exercise)
        first.changeNote("前回のメモ", for: exercise.id)
        await first.saveNote(for: exercise.id)
        await first.finish()

        let (second, repeated) = try await makeViewModel(dependencies)
        #expect(second.previousNote(for: repeated) == "前回のメモ")
        #expect(repeated.note == nil)
        await second.finish()

        let (third, again) = try await makeViewModel(dependencies)
        #expect(third.previousNote(for: again) == nil)
    }

    @Test func メモだけ書いたトレーニングの破棄も確かめる() async throws {
        let dependencies = try makeDependencies()
        let viewModel = ActiveWorkoutViewModel(dependencies: dependencies, languageCode: "ja")
        await viewModel.addExercise(.squat)
        #expect(!viewModel.discardLosesRecords)

        let exercise = try #require(viewModel.exercises.first)
        viewModel.beginNote(for: exercise)
        viewModel.changeNote("メモ", for: exercise.id)

        #expect(viewModel.hasNote(exercise))
        #expect(viewModel.discardLosesRecords)

        #expect(await viewModel.saveNote(for: exercise.id))
        #expect(viewModel.hasNote(try #require(viewModel.exercises.first)))
        #expect(viewModel.discardLosesRecords)

        viewModel.beginNote(for: try #require(viewModel.exercises.first))
        viewModel.changeNote(" ", for: exercise.id)
        #expect(!viewModel.discardLosesRecords)
    }

    @Test func 種目を入れ替えるとメモも書きかけも引き継がない() async throws {
        let dependencies = try makeDependencies()
        let viewModel = ActiveWorkoutViewModel(dependencies: dependencies, languageCode: "ja")
        await viewModel.addExercise(.squat)
        let exercise = try #require(viewModel.exercises.first)
        viewModel.beginNote(for: exercise)
        viewModel.changeNote("スクワットのメモ", for: exercise.id)
        await viewModel.saveNote(for: exercise.id, endsEditing: false)
        #expect(viewModel.exercises.first?.note == "スクワットのメモ")

        viewModel.replacingExerciseID = exercise.id
        await viewModel.choose(.benchPress)

        #expect(viewModel.exercises.map(\.exerciseID) == [Exercise.benchPress.id])
        #expect(viewModel.exercises.first?.note == nil)
        #expect(viewModel.noteDrafts.isEmpty)
    }
}
