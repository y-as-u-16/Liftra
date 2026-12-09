import Foundation
import Testing
@testable import Liftra

/// 分析の概観と種目ページ（Issue #84, #81）。月曜と水曜にトレーニングし、金曜に開いた状態を作る。
@MainActor
struct AnalyticsViewModelTests {
    private let day: TimeInterval = 86_400
    private let clock: SteppingClock
    private let calendar: Calendar

    init() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Tokyo")!
        calendar.firstWeekday = 2
        self.calendar = calendar
        // 2027-01-04（月）10:00 JST
        clock = SteppingClock(start: calendar.date(from: DateComponents(year: 2027, month: 1, day: 4, hour: 10))!)
    }

    private func makeDependencies(goals: InMemoryTrainingGoalRepository = InMemoryTrainingGoalRepository()) throws -> AppDependencies {
        AppDependencies(
            container: try LiftraModelContainer.make(inMemory: true),
            goals: goals,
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
    private func makeWeek(goals: InMemoryTrainingGoalRepository = InMemoryTrainingGoalRepository()) async throws
        -> (AppDependencies, mondayWorkout: Workout, wednesdayWorkout: Workout) {
        let dependencies = try makeDependencies(goals: goals)
        try await record([(.benchPress, 60, 10)], with: dependencies)
        clock.advance(by: 2 * day)
        try await record([(.benchPress, 70, 5), (.squat, 100, 5)], with: dependencies)
        clock.advance(by: 2 * day)
        let recent = try await dependencies.getRecentWorkouts.execute(limit: 2)
        return (dependencies, recent[1], recent[0])
    }

    private var benchGain: Double {
        70 * (1 + 5.0 / 30) - 60 * (1 + 10.0 / 30)
    }

    // MARK: 概観

    @Test func 概観は主要種目をBIG3のセット数順に並べ一番伸びた種目をひとことに出す() async throws {
        let (dependencies, _, wednesdayWorkout) = try await makeWeek()
        let viewModel = AnalyticsViewModel(dependencies: dependencies)

        await viewModel.load()

        #expect(viewModel.period == .threeMonths)
        #expect(viewModel.keyExercises.map(\.trend.exerciseID) == [Exercise.benchPress.id, Exercise.squat.id])
        let gain = try #require(viewModel.biggestGain)
        #expect(gain.exerciseID == Exercise.benchPress.id)
        #expect(abs((gain.change ?? 0) - benchGain) < 0.0001)
        #expect(viewModel.keyExercises.first?.weeksSinceBest == 0)
        #expect(viewModel.recentRecords.map(\.workoutID) == [wednesdayWorkout.id])
        #expect(viewModel.summary?.workoutCount == 2)
    }

    @Test func ピン留めした種目を概観の先頭に出す() async throws {
        let (dependencies, _, _) = try await makeWeek()
        _ = await dependencies.analyticsPreferences.togglePin(Exercise.squat.id)
        let viewModel = AnalyticsViewModel(dependencies: dependencies)

        await viewModel.load()

        #expect(viewModel.keyExercises.first?.trend.exerciseID == Exercise.squat.id)
        #expect(viewModel.keyExercises.map(\.isPinned) == [true] + Array(repeating: false, count: viewModel.keyExercises.count - 1))
    }

    @Test func 合計は同じ長さの前の期間と比べ全期間では比べない() async throws {
        let dependencies = try makeDependencies()
        try await record([(.benchPress, 60, 10)], with: dependencies)
        clock.advance(by: 100 * day)
        try await record([(.benchPress, 60, 10)], with: dependencies)
        try await record([(.squat, 100, 5)], with: dependencies)
        let viewModel = AnalyticsViewModel(dependencies: dependencies)

        await viewModel.load()
        #expect(viewModel.summary?.workoutCount == 2)
        #expect(viewModel.previousSummary?.workoutCount == 1)

        await viewModel.select(period: .all)
        #expect(viewModel.summary?.workoutCount == 3)
        #expect(viewModel.previousSummary == nil)
    }

    @Test func 期間内に記録が無くても過去の記録があれば主要種目と最新値を出す() async throws {
        let dependencies = try makeDependencies()
        try await record([(.benchPress, 60, 10)], with: dependencies)
        clock.advance(by: 40 * day)
        let viewModel = AnalyticsViewModel(dependencies: dependencies)

        await viewModel.select(period: .oneMonth)

        #expect(viewModel.hasAnyWorkouts)
        #expect(!viewModel.hasWorkoutsInPeriod)
        let card = try #require(viewModel.keyExercises.first)
        #expect(card.trend.values.isEmpty)
        #expect(card.trend.latest != nil)
    }

    @Test func 記録が無ければ概観は空の状態になる() async throws {
        let viewModel = AnalyticsViewModel(dependencies: try makeDependencies())

        await viewModel.load()

        #expect(viewModel.hasLoaded)
        #expect(!viewModel.hasAnyWorkouts)
        #expect(viewModel.keyExercises.isEmpty)
    }

    @Test func 部位のバランスはホームと同じ目安で19部位を並べ部位ごとの推移を出せる() async throws {
        let (dependencies, _, _) = try await makeWeek(goals: InMemoryTrainingGoalRepository(weeklySetTarget: 6))
        let viewModel = AnalyticsViewModel(dependencies: dependencies)

        await viewModel.load()

        #expect(viewModel.weeklySetTarget == 6)
        #expect(viewModel.muscleRows.count == Muscle.allCases.count)
        let mostTrained = try #require(viewModel.muscleRows.last)
        #expect(mostTrained.setsPerWeek > 0)
        let trend = viewModel.muscleTrend(for: mostTrained.muscle)
        #expect(trend.last?.sets ?? 0 > 0)
        #expect(trend.count == viewModel.weeks.count)
    }

    @Test func すべての種目は記録のある種目を停滞の週数つきで並べる() async throws {
        let (dependencies, _, _) = try await makeWeek()
        let viewModel = AnalyticsViewModel(dependencies: dependencies)

        await viewModel.load()

        #expect(Set(viewModel.allExercises.map(\.trend.exerciseID)) == [Exercise.benchPress.id, Exercise.squat.id])
        #expect(viewModel.allExercises.allSatisfy { $0.weeksSinceBest == 0 })
    }

    // MARK: 種目ページ

    @Test func 種目ページは自己ベストと最近の記録と期間の増減を出す() async throws {
        let (dependencies, mondayWorkout, wednesdayWorkout) = try await makeWeek()
        let viewModel = ExerciseAnalyticsViewModel(exerciseID: Exercise.benchPress.id, period: .threeMonths, dependencies: dependencies)

        await viewModel.load()

        #expect(viewModel.exerciseName == "ベンチプレス")
        #expect(viewModel.availableMetrics == [.estimatedOneRepMax, .maxWeight])
        #expect(abs((viewModel.change ?? 0) - benchGain) < 0.0001)
        #expect(viewModel.bests.topWeight?.value == 70)
        #expect(viewModel.bests.topWeight?.workoutID == wednesdayWorkout.id)
        #expect(viewModel.recentPoints.map(\.workoutID) == [wednesdayWorkout.id, mondayWorkout.id])
        #expect(viewModel.weeksSinceBest == 0)
        #expect(!viewModel.isPinned)
    }

    @Test func 指標を最大重量に切り替えると重量で増減を出す() async throws {
        let (dependencies, _, _) = try await makeWeek()
        let viewModel = ExerciseAnalyticsViewModel(exerciseID: Exercise.benchPress.id, period: .threeMonths, dependencies: dependencies)
        await viewModel.load()

        viewModel.metric = .maxWeight

        #expect(viewModel.chartValues.map(\.value) == [60, 70])
        #expect(viewModel.change == 10)
    }

    @Test func 種目ページでピン留めすると保存され概観に反映される() async throws {
        let (dependencies, _, _) = try await makeWeek()
        let page = ExerciseAnalyticsViewModel(exerciseID: Exercise.squat.id, period: .threeMonths, dependencies: dependencies)
        await page.load()

        await page.togglePin()

        #expect(page.isPinned)
        let overview = AnalyticsViewModel(dependencies: dependencies)
        await overview.load()
        #expect(overview.keyExercises.first?.trend.exerciseID == Exercise.squat.id)
    }

    @Test func 種目ページは期間内に記録が無くても過去の自己ベストと記録を出す() async throws {
        let dependencies = try makeDependencies()
        try await record([(.benchPress, 60, 10)], with: dependencies)
        clock.advance(by: 40 * day)
        let viewModel = ExerciseAnalyticsViewModel(exerciseID: Exercise.benchPress.id, period: .oneMonth, dependencies: dependencies)

        await viewModel.load()

        #expect(viewModel.chartValues.isEmpty)
        #expect(viewModel.bests.topWeight?.value == 60)
        #expect(viewModel.recentPoints.count == 1)
        #expect(viewModel.weeksSinceBest == 5)
    }
}
