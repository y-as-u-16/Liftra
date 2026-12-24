import Foundation
import Testing
import UIKit
@testable import Liftra

private let day: TimeInterval = 86_400

private extension Exercise {
    static let assistedPullUp = Exercise(
        id: UUID(), masterKey: "assisted_pull_up", names: ["ja": "アシストプルアップ", "en": "Assisted Pull-Up"], aliases: [],
        muscleTargets: [MuscleTarget(muscle: .lats, emphasis: .high)],
        equipment: .machine, trackingType: .assistedWeightAndReps, isCustom: false
    )
    static let dips = Exercise(
        id: UUID(), masterKey: "dips", names: ["ja": "ディップス", "en": "Dips"], aliases: [],
        muscleTargets: [
            MuscleTarget(muscle: .lowerChest, emphasis: .high),
            MuscleTarget(muscle: .triceps, emphasis: .medium),
            MuscleTarget(muscle: .frontDelts, emphasis: .low),
        ],
        equipment: .bodyweight, trackingType: .repsOnly, isCustom: false
    )
}

private func workout(daysLater days: Double = 0, _ plan: [(Exercise, [SetInput])]) throws -> Workout {
    var clock = FixedClock.date.addingTimeInterval(days * day)
    var workout = Workout.start(name: "胸の日", at: clock)
    for (exercise, sets) in plan {
        for set in sets {
            clock = clock.addingTimeInterval(60)
            (workout, _) = try workout.loggingSet(set, for: exercise, languageCode: "ja", at: clock)
        }
    }
    return try workout.finished(at: clock.addingTimeInterval(60))
}

private func set(_ weight: Double?, _ reps: Int, _ type: SetType = .normal) -> SetInput {
    SetInput(weightKg: weight, reps: reps, setType: type, source: .manual)
}

/// 共有する画像の中身（Issue #131）。
struct WorkoutShareTests {
    private func share(_ workout: Workout, history: [Workout] = [], exercises: [Exercise] = [.benchPress, .squat, .dips]) -> WorkoutShare {
        WorkoutShare(workout: workout, history: history, exercises: exercises)
    }

    @Test func 一番重いセットを載せ同じ重さなら回数の多い方を選ぶ() throws {
        let result = share(try workout([(.benchPress, [set(80, 6), set(80, 8), set(70, 12)])]))

        #expect(result.entries.map(\.topSet.weightKg) == [80])
        #expect(result.entries.map(\.topSet.reps) == [8])
    }

    @Test func ウォームアップは行にも合計にも人体図にも入れない() throws {
        let result = share(try workout([
            (.squat, [set(200, 1, .warmup)]),
            (.benchPress, [set(100, 5, .warmup), set(80, 8)]),
        ]))

        #expect(result.entries.map(\.name) == ["ベンチプレス"])
        #expect(result.entries.first?.topSet.weightKg == 80)
        #expect(result.setCount == 1)
        #expect(result.totalVolumeKg == 640)
        #expect(result.muscles.map(\.muscle.group) == [.chest])
    }

    @Test func ドロップセットは総重量に入れセット数には数えない() throws {
        let result = share(try workout([(.benchPress, [set(80, 8), set(60, 10, .dropSet)])]))

        #expect(result.setCount == 1)
        #expect(result.entries.first?.setCount == 1)
        #expect(result.totalVolumeKg == 640 + 600)
    }

    @Test func 自重だけの日は総重量が0になり自重の種目だと分かる() throws {
        let result = share(try workout([(.dips, [set(nil, 10), set(nil, 12)])]))

        #expect(result.totalVolumeKg == 0)
        #expect(result.entries.first?.topSet.reps == 12)
        #expect(result.entries.first?.weightMeaning == .addedToBodyweight)
    }

    @Test func 人体図はその日に一番やった部位を基準に3段階で塗る() throws {
        // 下部胸 2 / 上腕三頭筋 1.2 / 前部三角筋 0.6
        let result = share(try workout([(.dips, [set(nil, 10), set(nil, 12)])]))

        #expect(result.muscles == [
            MuscleTarget(muscle: .lowerChest, emphasis: .high),
            MuscleTarget(muscle: .triceps, emphasis: .medium),
            MuscleTarget(muscle: .frontDelts, emphasis: .low),
        ])
    }

    @Test func 一番やった部位の3分の2は濃く3分の1は中くらいに塗る() throws {
        func exercise(_ muscle: Muscle) -> Exercise {
            Exercise(
                id: UUID(), masterKey: nil, names: ["ja": "種目"], aliases: [],
                muscleTargets: [MuscleTarget(muscle: muscle, emphasis: .high)],
                equipment: .machine, trackingType: .weightAndReps, isCustom: true
            )
        }
        let plan = [(exercise(.midChest), 6), (exercise(.triceps), 4), (exercise(.frontDelts), 3), (exercise(.lats), 2), (exercise(.glutes), 1)]
        let day = try workout(plan.map { ($0.0, Array(repeating: set(20, 10), count: $0.1)) })

        let muscles = share(day, exercises: plan.map(\.0)).muscles

        #expect(Dictionary(uniqueKeysWithValues: muscles.map { ($0.muscle, $0.emphasis) }) == [
            .midChest: .high, .triceps: .high, .frontDelts: .medium, .lats: .medium, .glutes: .low,
        ])
    }

    @Test func 自重の種目は同じ重さで回数が増えたときだけ自己ベストの印を付ける() throws {
        let earlier = try workout(daysLater: -3, [(.dips, [set(5, 10)])])

        let moreReps = share(try workout([(.dips, [set(5, 12)])]), history: [earlier])
        let moreWeight = share(try workout([(.dips, [set(10, 5)])]), history: [earlier])

        #expect(moreReps.entries.first?.isPersonalRecord == true)
        #expect(moreWeight.entries.first?.isPersonalRecord == false)
    }

    @Test func 部位の分からない種目だけの日は人体図を塗らない() throws {
        let cardio = Exercise.fixture(ja: "バーピー")

        let result = share(try workout([(cardio, [set(nil, 20)])]), exercises: [cardio])

        #expect(result.muscles.isEmpty)
        #expect(result.entries.count == 1)
    }

    @Test func 前の記録を超えた種目にだけ自己ベストの印を付ける() throws {
        let earlier = try workout(daysLater: -3, [(.benchPress, [set(75, 8)]), (.squat, [set(100, 5)])])
        let later = try workout(daysLater: 3, [(.benchPress, [set(100, 8)])])
        let today = try workout([(.benchPress, [set(80, 8)]), (.squat, [set(90, 5)])])

        let result = share(today, history: [earlier, today, later])

        #expect(result.entries.map(\.isPersonalRecord) == [true, false])
    }

    @Test func 自己ベストの印は画像に出るトップセットが更新したときだけ付ける() throws {
        let earlier = try workout(daysLater: -3, [(.benchPress, [set(100, 5), set(80, 10)])])
        let today = try workout([(.benchPress, [set(100, 5), set(80, 12)])])

        let entry = try #require(share(today, history: [earlier]).entries.first)

        #expect(entry.topSet.weightKg == 100)
        #expect(!entry.isPersonalRecord)
    }

    @Test func 補助の種目は補助が軽いセットを選び補助を減らしたときだけ自己ベストの印を付ける() throws {
        let earlier = try workout(daysLater: -3, [(.assistedPullUp, [set(30, 8)])])
        let today = try workout([(.assistedPullUp, [set(40, 8), set(20, 5), set(20, 6)])])

        let entry = try #require(share(today, history: [earlier], exercises: [.assistedPullUp]).entries.first)

        #expect(entry.topSet.weightKg == 20)
        #expect(entry.topSet.reps == 6)

        let lighter = try workout([(.assistedPullUp, [set(20, 6)])])
        #expect(share(lighter, history: [earlier], exercises: [.assistedPullUp]).entries.first?.isPersonalRecord == true)
        let heavier = try workout([(.assistedPullUp, [set(40, 8)])])
        #expect(share(heavier, history: [earlier], exercises: [.assistedPullUp]).entries.first?.isPersonalRecord == false)
    }

    @Test func 終えていない日とウォームアップだけの日は共有できない() throws {
        #expect(!Workout.fixture().isShareable)
        #expect(!(try workout([(.benchPress, [set(40, 10, .warmup)])]).isShareable))
        #expect(try workout([(.benchPress, [set(80, 8)])]).isShareable)
    }
}

struct WorkoutShareTextTests {
    private func text(_ exercise: Exercise, _ input: SetInput) throws -> String {
        let share = WorkoutShare(workout: try workout([(exercise, [input])]), history: [], exercises: [exercise])
        return WorkoutShareText.topSet(try #require(share.entries.first))
    }

    @Test func 重さのあるセットは重さと回数を出す() throws {
        #expect(try text(.benchPress, set(82.5, 8)) == "82.5 kg × 8")
    }

    @Test func 自重に足した重りは足した分だと分かるように出す() throws {
        #expect(try text(.dips, set(10, 8)) == "+10 kg × 8")
    }

    @Test func 重さの無いセットに0kgを出さない() throws {
        #expect(try text(.dips, set(nil, 12)) == String(localized: "Bodyweight × \(12)"))
        #expect(try text(.pushUp, set(nil, 12)) == String(localized: "\(12) reps"))
        #expect(try text(.dips, set(0, 12)) == String(localized: "Bodyweight × \(12)"))
    }

    @Test func 補助の種目は補助の重さだと分かるように出す() throws {
        #expect(try text(.assistedPullUp, set(20, 6)) == String(localized: "Assist \("20 kg × 6")"))
        #expect(try text(.assistedPullUp, set(nil, 6)) == String(localized: "Bodyweight × \(6)"))
    }

    private func share(entryCount: Int, setsPerEntry: (Int) -> Int = { _ in 1 }, muscles: [MuscleTarget]) throws -> WorkoutShare {
        let exercises = (1...entryCount).map { number in
            Exercise(
                id: UUID(), masterKey: nil, names: ["ja": "種目\(number)"], aliases: [],
                muscleTargets: muscles, equipment: .machine, trackingType: .weightAndReps, isCustom: true
            )
        }
        let plan = exercises.enumerated().map { index, exercise in
            (exercise, Array(repeating: set(20, 10), count: setsPerEntry(index + 1)))
        }
        return WorkoutShare(workout: try workout(plan), history: [], exercises: exercises)
    }

    @Test func 読み上げの説明も画像に出ない種目は件数だけにする() throws {
        let share = try share(
            entryCount: 6,
            setsPerEntry: { $0 == 6 ? 3 : 2 },
            muscles: [MuscleTarget(muscle: .midChest, emphasis: .high)]
        )

        let description = WorkoutShareText.accessibilityDescription(share)

        #expect(share.listedEntries.map(\.name) == ["種目1", "種目2", "種目3", "種目4"])
        #expect(!description.contains("種目5"))
        #expect(description.contains(String(localized: "+\(2) more exercises · \(5) sets")))
    }

    @Test(arguments: [(5, 5), (6, 4)])
    func 人体図がある日は5種目まで出す(count: Int, listed: Int) throws {
        let share = try share(entryCount: count, muscles: [MuscleTarget(muscle: .midChest, emphasis: .high)])

        #expect(share.listedEntries.count == listed)
        #expect(share.unlistedEntries.count == count - listed)
    }

    @Test(arguments: [(10, 10), (11, 9)])
    func 人体図が無い日は10種目まで出す(count: Int, listed: Int) throws {
        let share = try share(entryCount: count, muscles: [])

        #expect(share.listedEntries.count == listed)
        #expect(share.unlistedEntries.count == count - listed)
    }

    @Test func 読み上げの説明に総重量が入り同じ部位は1回だけ読む() throws {
        let share = try share(entryCount: 1, muscles: [
            MuscleTarget(muscle: .upperChest, emphasis: .high),
            MuscleTarget(muscle: .midChest, emphasis: .high),
        ])

        let description = WorkoutShareText.accessibilityDescription(share)

        #expect(description.contains("\(String(localized: "Total Volume")) 200 kg"))
        #expect(description.hasSuffix(String(localized: "Muscles worked: \(String(localized: MuscleGroup.chest.displayName))")))
    }

    @Test func 自重だけの日の読み上げは総重量の代わりに種目数を入れる() throws {
        let share = WorkoutShare(workout: try workout([(.dips, [set(nil, 10)])]), history: [], exercises: [.dips])

        let description = WorkoutShareText.accessibilityDescription(share)

        #expect(description.contains("\(String(localized: "Exercise Count")) 1"))
        #expect(!description.contains(String(localized: "Total Volume")))
    }

    @Test func 読み上げの説明に種目と鍛えた部位が入る() throws {
        let share = WorkoutShare(workout: try workout([(.benchPress, [set(80, 8)])]), history: [], exercises: [.benchPress])

        let description = WorkoutShareText.accessibilityDescription(share)

        #expect(description.contains("胸の日"))
        #expect(description.contains("ベンチプレス 80 kg × 8"))
        #expect(description.contains(String(localized: MuscleGroup.chest.displayName)))
    }

    @Test func 読み上げの説明に時間と自己ベストが入る() throws {
        let earlier = try workout(daysLater: -3, [(.benchPress, [set(75, 8)])])
        let today = try workout([(.benchPress, [set(80, 8)])])
        let share = WorkoutShare(workout: today, history: [earlier, today], exercises: [.benchPress])

        let description = WorkoutShareText.accessibilityDescription(share)

        #expect(description.contains(WorkoutFormat.durationText(share.duration)))
        #expect(description.contains("80 kg × 8 \(String(localized: "PR"))"))
    }
}

@MainActor
struct WorkoutShareViewModelTests {
    private func makeDependencies() throws -> AppDependencies {
        AppDependencies(
            container: try LiftraModelContainer.make(inMemory: true),
            goals: InMemoryTrainingGoalRepository(),
            builtIns: StubBuiltInExerciseSource(exercises: [.benchPress, .squat]),
            languageCode: "ja",
            defaultWorkoutName: "トレーニング",
            now: SteppingClock().now
        )
    }

    private func finishOne(_ dependencies: AppDependencies) async throws -> Workout {
        _ = try await dependencies.logSet.execute(exerciseID: Exercise.benchPress.id, input: .fixture())
        return try await dependencies.finishWorkout.execute()
    }

    private func image(of viewModel: WorkoutShareViewModel) -> WorkoutShareImage? {
        if case .ready(let image) = viewModel.state { image } else { nil }
    }

    private func failure(of viewModel: WorkoutShareViewModel) -> LocalizedStringResource? {
        if case .failed(let message) = viewModel.state { message } else { nil }
    }

    @Test func 開くと投稿用の大きさで画像ができ切り替えるとストーリーズ用になる() async throws {
        let dependencies = try makeDependencies()
        let viewModel = WorkoutShareViewModel(workoutID: try await finishOne(dependencies).id, dependencies: dependencies)

        await viewModel.load()
        let post = try #require(image(of: viewModel)?.image.cgImage)
        viewModel.format = .story
        let story = try #require(image(of: viewModel)?.image.cgImage)

        #expect((post.width, post.height) == (1080, 1350))
        #expect((story.width, story.height) == (1080, 1920))
    }

    @Test func 画像を作れなければ失敗を伝えやり直すと作れる() async throws {
        let dependencies = try makeDependencies()
        var isBroken = true
        let viewModel = WorkoutShareViewModel(workoutID: try await finishOne(dependencies).id, dependencies: dependencies) { share, format in
            isBroken ? nil : WorkoutShareViewModel.renderCard(share, format: format)
        }

        await viewModel.load()
        #expect(failure(of: viewModel)?.key == "Couldn't create the image.")

        isBroken = false
        await viewModel.load()
        #expect(image(of: viewModel) != nil)
    }

    @Test func 消された記録なら見つからないと伝える() async throws {
        let viewModel = WorkoutShareViewModel(workoutID: UUID(), dependencies: try makeDependencies())

        await viewModel.load()

        #expect(failure(of: viewModel)?.key == WorkoutError.workoutNotFound.localizedStringResource.key)
    }

    @Test func 過去の記録の詳細からその記録を共有できる() async throws {
        let dependencies = try makeDependencies()
        let finished = try await finishOne(dependencies)
        let viewModel = WorkoutDetailViewModel(id: finished.id, dependencies: dependencies).makeShare()

        await viewModel.load()

        #expect(image(of: viewModel) != nil)
        #expect(viewModel.share?.date == finished.startedAt)
    }

    @Test func 自己ベストは保存済みの前の記録と比べる() async throws {
        let dependencies = try makeDependencies()
        func finish(_ input: SetInput) async throws -> Bool? {
            _ = try await dependencies.logSet.execute(exerciseID: Exercise.benchPress.id, input: input)
            let finished = try await dependencies.finishWorkout.execute()
            return try await dependencies.getWorkoutShare.execute(id: finished.id).entries.first?.isPersonalRecord
        }

        #expect(try await finish(set(80, 8)) == false)
        #expect(try await finish(set(85, 8)) == true)
        #expect(try await finish(set(70, 5)) == false)
    }

    @Test func 本番のセットが無い記録からは画像を作らない() async throws {
        let dependencies = try makeDependencies()
        _ = try await dependencies.logSet.execute(exerciseID: Exercise.benchPress.id, input: set(40, 10, .warmup))
        let finished = try await dependencies.finishWorkout.execute()

        await #expect(throws: WorkoutError.workoutNotFound) {
            try await dependencies.getWorkoutShare.execute(id: finished.id)
        }
    }

    /// 無いと「画像を保存」で落ちる。object(forInfoDictionaryKey:) は訳だけが残っていても値を返すため使わない。
    @Test func 写真に追加する許可の説明文がある() {
        #expect(Bundle.main.infoDictionary?["NSPhotoLibraryAddUsageDescription"] != nil)
    }

    @Test func 共有の画像を作っても記録は変わらない() async throws {
        let dependencies = try makeDependencies()
        let finished = try await finishOne(dependencies)

        let viewModel = WorkoutShareViewModel(workoutID: finished.id, dependencies: dependencies)
        await viewModel.load()
        #expect(image(of: viewModel) != nil)

        #expect(try await dependencies.getWorkout.execute(id: finished.id) == finished)
    }

    @Test func 非表示にした種目の部位も塗る() async throws {
        let dependencies = try makeDependencies()
        let finished = try await finishOne(dependencies)
        _ = try await dependencies.archiveExercise.archive(id: Exercise.benchPress.id)

        let share = try await dependencies.getWorkoutShare.execute(id: finished.id)

        #expect(share.muscles.map(\.muscle.group) == [.chest])
    }

    @Test func 終えた直後のまとめから共有できる() async throws {
        let dependencies = try makeDependencies()
        let viewModel = ActiveWorkoutViewModel(dependencies: dependencies, languageCode: "ja")
        _ = try await dependencies.logSet.execute(exerciseID: Exercise.benchPress.id, input: .fixture())
        await viewModel.load()
        #expect(!viewModel.canShare)

        await viewModel.finish()

        #expect(viewModel.canShare)
        let share = try #require(viewModel.makeShare())
        await share.load()
        #expect(image(of: share) != nil)
    }
}
