import Foundation
import Testing
@testable import Liftra

/// 履歴カレンダー・詳細・分析の ViewModel。月曜と水曜にトレーニングし、金曜に開いた状態を作る。
@MainActor
struct HistoryAnalyticsViewModelTests {
    private let day: TimeInterval = 86_400
    private let clock: SteppingClock
    private let calendar: Calendar
    private let monday: Date

    init() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Tokyo")!
        calendar.firstWeekday = 2
        self.calendar = calendar
        // 2027-01-04（月）10:00 JST
        monday = calendar.date(from: DateComponents(year: 2027, month: 1, day: 4, hour: 10))!
        clock = SteppingClock(start: monday)
    }

    private func makeDependencies() throws -> AppDependencies {
        AppDependencies(
            container: try LiftraModelContainer.make(inMemory: true),
            goals: InMemoryTrainingGoalRepository(),
            builtIns: StubBuiltInExerciseSource(exercises: [.benchPress, .squat]),
            languageCode: "ja",
            defaultWorkoutName: "トレーニング",
            calendar: calendar,
            now: clock.now
        )
    }

    private func record(_ sets: [(Exercise, Double, Int)], with dependencies: AppDependencies) async throws {
        for (exercise, weight, reps) in sets {
            _ = try await dependencies.logSet.execute(
                exerciseID: exercise.id,
                input: SetInput(weightKg: weight, reps: reps, source: .manual)
            )
        }
        _ = try await dependencies.finishWorkout.execute()
    }

    /// 月曜：ベンチ 60×10。水曜：ベンチ 70×5・スクワット 100×5。金曜に開く。
    private func makeWeek() async throws -> (AppDependencies, mondayWorkout: Workout, wednesdayWorkout: Workout) {
        let dependencies = try makeDependencies()
        try await record([(.benchPress, 60, 10)], with: dependencies)
        clock.advance(by: 2 * day)
        try await record([(.benchPress, 70, 5), (.squat, 100, 5)], with: dependencies)
        clock.advance(by: 2 * day)
        let recent = try await dependencies.getRecentWorkouts.execute(limit: 2)
        return (dependencies, recent[1], recent[0])
    }

    // MARK: 履歴

    @Test func 月の一覧は新しい順で日付を選ぶとその日だけになり同じ日をもう一度選ぶと戻る() async throws {
        let (dependencies, mondayWorkout, wednesdayWorkout) = try await makeWeek()
        let viewModel = HistoryViewModel(dependencies: dependencies)

        await viewModel.load()
        #expect(viewModel.listedWorkouts.map(\.id) == [wednesdayWorkout.id, mondayWorkout.id])
        #expect(viewModel.month?.trainingDayCount == 2)
        #expect(viewModel.consecutiveWeeks == 1)

        viewModel.select(monday)
        #expect(viewModel.listedWorkouts.map(\.id) == [mondayWorkout.id])

        viewModel.select(monday)
        #expect(viewModel.listedWorkouts.count == 2)
    }

    @Test func 前の月へ移ると一覧が空になり今日へ戻れる() async throws {
        let (dependencies, _, _) = try await makeWeek()
        let viewModel = HistoryViewModel(dependencies: dependencies)
        await viewModel.load()

        await viewModel.showMonth(offset: -1)
        #expect(!viewModel.isShowingCurrentMonth)
        #expect(viewModel.listedWorkouts.isEmpty)
        #expect(viewModel.totalWorkoutCount == 2)

        await viewModel.showToday()
        #expect(viewModel.isShowingCurrentMonth)
        #expect(viewModel.listedWorkouts.count == 2)
    }

    // MARK: 詳細

    @Test func 詳細は前の記録を上回ったセットに自己ベストの印を付ける() async throws {
        let (dependencies, _, wednesdayWorkout) = try await makeWeek()
        let viewModel = WorkoutDetailViewModel(id: wednesdayWorkout.id, dependencies: dependencies)

        await viewModel.load()

        let benchSet = try #require(wednesdayWorkout.exercises.first { $0.exerciseID == Exercise.benchPress.id }?.sets.first)
        #expect(viewModel.recordMarks[benchSet.id] == [.maxWeight, .estimatedOneRepMax])
        #expect(viewModel.recordMarks.count == 1)
    }

    @Test func 詳細から削除すると履歴から消える() async throws {
        let (dependencies, mondayWorkout, wednesdayWorkout) = try await makeWeek()
        let viewModel = WorkoutDetailViewModel(id: mondayWorkout.id, dependencies: dependencies)

        await viewModel.delete()

        #expect(viewModel.isDeleted)
        let history = HistoryViewModel(dependencies: dependencies)
        await history.load()
        #expect(history.listedWorkouts.map(\.id) == [wednesdayWorkout.id])
    }

    @Test func 見つからないトレーニングの詳細はエラーを出す() async throws {
        let viewModel = WorkoutDetailViewModel(id: UUID(), dependencies: try makeDependencies())

        await viewModel.load()

        #expect(viewModel.workout == nil)
        #expect(viewModel.errorMessage != nil)
    }

    // MARK: 分析

    @Test func 分析は最もセット数の多い種目を選び推定1RMの増減と自己ベストを出す() async throws {
        let (dependencies, _, wednesdayWorkout) = try await makeWeek()
        let viewModel = AnalyticsViewModel(dependencies: dependencies)

        await viewModel.load()

        #expect(viewModel.period == .threeMonths)
        #expect(viewModel.summary?.workoutCount == 2)
        #expect(viewModel.selectedExerciseID == Exercise.benchPress.id)
        #expect(viewModel.availableMetrics == [.estimatedOneRepMax, .maxWeight])
        let change = try #require(viewModel.change)
        #expect(abs(change - (70 * (1 + 5.0 / 30) - 60 * (1 + 10.0 / 30))) < 0.0001)
        #expect(viewModel.recentRecords.map(\.workoutID) == [wednesdayWorkout.id])
        #expect(viewModel.daysSinceLastRecord == 2)
        #expect(viewModel.muscleLoads.first?.group == .chest)
    }

    @Test func 指標を最大重量に切り替えると重量で増減を出す() async throws {
        let (dependencies, _, _) = try await makeWeek()
        let viewModel = AnalyticsViewModel(dependencies: dependencies)
        await viewModel.load()

        viewModel.metric = .maxWeight

        #expect(viewModel.chartValues.map(\.value) == [60, 70])
        #expect(viewModel.change == 10)
    }

    @Test func 分析で選んだ種目は次に開いたときも選ばれている() async throws {
        let (dependencies, _, _) = try await makeWeek()
        let first = AnalyticsViewModel(dependencies: dependencies)
        await first.load()

        await first.selectExercise(Exercise.squat.id)
        let reopened = AnalyticsViewModel(dependencies: dependencies)
        await reopened.load()

        #expect(reopened.selectedExerciseID == Exercise.squat.id)
    }

    @Test func 前に見た種目を記録から消していたら主要種目を選ぶ() async throws {
        let (dependencies, _, _) = try await makeWeek()
        await dependencies.analyticsExercisePreference.save(UUID())
        let viewModel = AnalyticsViewModel(dependencies: dependencies)

        await viewModel.load()

        #expect([Exercise.benchPress.id, Exercise.squat.id].contains(viewModel.selectedExerciseID))
    }

    @Test func 分析の部位別はホームの筋肉マップと同じ細かい部位の値を持つ() async throws {
        let (dependencies, _, _) = try await makeWeek()
        let viewModel = AnalyticsViewModel(dependencies: dependencies)
        await viewModel.load()

        let chest = try #require(viewModel.muscleLoads.first { $0.group == .chest })

        #expect(chest.setsPerWeek > 0)
        #expect(viewModel.muscleLoads.allSatisfy { $0.setsPerWeek >= MuscleLoads.minimumShown })
    }

    @Test func 記録が無ければ分析は空の状態になる() async throws {
        let viewModel = AnalyticsViewModel(dependencies: try makeDependencies())

        await viewModel.load()

        #expect(viewModel.hasLoaded)
        #expect(!viewModel.hasWorkouts)
        #expect(viewModel.selectedExerciseID == nil)
    }

    // MARK: ホーム

    @Test func 直近をルーティンなしで行った人には自由に開始を主ボタンにする() async throws {
        let dependencies = try makeDependencies()
        _ = try await dependencies.saveRoutine.execute(.fixture(name: "胸", exercises: [(.benchPress, 3)]))
        let viewModel = HomeViewModel(dependencies: dependencies)
        await viewModel.load()
        #expect(!viewModel.prefersFreeStart)

        try await record([(.squat, 100, 5)], with: dependencies)
        await viewModel.load()

        #expect(viewModel.nextRoutine != nil)
        #expect(viewModel.prefersFreeStart)
    }
}
