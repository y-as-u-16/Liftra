import Foundation
import SwiftUI
import Testing
@testable import Liftra

// simctl のスクショには Live Activity が写らないため、同じビューを ImageRenderer で画像にする。
// 書き出し先を環境変数で渡したときだけ動く（CI では動かない）。文言の一部はプロセスの言語に従うため言語も指定する:
//   TEST_RUNNER_LIFTRA_SNAPSHOT_DIR=<dir> xcodebuild test -testLanguage ja -only-testing:LiftraTests/RestLiveActivitySnapshotTests
private let snapshotDirectory = ProcessInfo.processInfo.environment["LIFTRA_SNAPSHOT_DIR"].flatMap { $0.isEmpty ? nil : $0 }

@MainActor
@Suite(.enabled(if: snapshotDirectory != nil))
struct RestLiveActivitySnapshotTests {
    private static let restElapsed: TimeInterval = 40

    private func restingWorkout() throws -> (name: String, state: RestActivityAttributes.ContentState) {
        let routine = Routine.fixture(name: "胸の日", exercises: [(.benchPress, 3)])
        let startedAt = Date().addingTimeInterval(-Self.restElapsed)
        var workout = Workout.start(routine: routine, exercises: [.benchPress], previousRecords: [:], languageCode: "ja", at: startedAt)
        workout = try workout.applying(
            .completeSet(setID: workout.exercises[0].sets[0].id, weightKg: 60, reps: 8, source: .manual),
            at: startedAt
        )
        let rest = try #require(workout.rest)
        return (workout.name, RestLiveActivityController.state(for: workout, rest: rest))
    }

    @Test func ロック画面() throws {
        let (name, state) = try restingWorkout()
        try write(LockScreenMock(workoutName: name, state: state, isStale: false), named: "phase3-03-live-activity-lock-screen")
        var over = state
        over.endsAt = Date()
        over.startedAt = over.endsAt.addingTimeInterval(-state.endsAt.timeIntervalSince(state.startedAt))
        try write(LockScreenMock(workoutName: name, state: over, isStale: true), named: "phase3-04-live-activity-lock-screen-over")
    }

    @Test func DynamicIsland() throws {
        let (_, state) = try restingWorkout()
        try write(IslandMock(state: state), named: "phase3-05-dynamic-island")
    }

    @Test func AppleWatchのSmartStack() throws {
        let (_, state) = try restingWorkout()
        try write(WatchSmartStackMock(state: state, isStale: false), named: "watch-01-smart-stack")
        try write(WatchSmartStackMock(state: state, isStale: true), named: "watch-02-smart-stack-over")

        var long = state
        long.nextSetText = "次は インクラインダンベルベンチプレス 102.5kg × 10回"
        try write(WatchSmartStackMock(state: long, isStale: false), named: "watch-03-smart-stack-long")
        try write(
            WatchSmartStackMock(state: long, isStale: false).environment(\.dynamicTypeSize, .accessibility5),
            named: "watch-04-smart-stack-long-large-text"
        )
        try write(
            WatchSmartStackMock(state: long, isStale: true).environment(\.dynamicTypeSize, .accessibility5),
            named: "watch-05-smart-stack-over-large-text"
        )
    }

    private func write(_ view: some View, named name: String) throws {
        let renderer = ImageRenderer(content: view.environment(\.locale, Locale(identifier: "ja")))
        renderer.scale = 3
        let image = try #require(renderer.uiImage)
        let data = try #require(image.pngData())
        let directory = URL(filePath: try #require(snapshotDirectory))
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try data.write(to: directory.appending(path: "\(name).png"))
    }
}

private let deviceWidth: CGFloat = 402

private struct Wallpaper: View {
    var body: some View {
        LinearGradient(colors: [Color(red: 0.16, green: 0.2, blue: 0.36), Color(red: 0.45, green: 0.3, blue: 0.5)], startPoint: .top, endPoint: .bottom)
    }
}

private struct LockScreenMock: View {
    let workoutName: String
    let state: RestActivityAttributes.ContentState
    let isStale: Bool

    var body: some View {
        VStack(spacing: 24) {
            VStack(spacing: 0) {
                Text("12月2日 水曜日").font(.title3.weight(.semibold))
                Text("17:41").font(.system(size: 96, weight: .semibold, design: .rounded))
            }
            .foregroundStyle(.white.opacity(0.9))
            RestLockScreenView(workoutName: workoutName, state: state, isStale: isStale)
                .background(Color.black.opacity(0.85), in: .rect(cornerRadius: 24))
                .padding(.horizontal, 14)
        }
        .padding(.vertical, 48)
        .frame(width: deviceWidth)
        .background(Wallpaper())
    }
}

private struct IslandMock: View {
    let state: RestActivityAttributes.ContentState

    var body: some View {
        VStack(spacing: 32) {
            HStack {
                RestIslandIcon()
                Spacer(minLength: 120)
                RestIslandCompactTrailing(state: state)
            }
            .padding(.horizontal, 16)
            .frame(height: 37)
            .background(.black, in: .capsule)
            .fixedSize()

            VStack(spacing: 8) {
                HStack(alignment: .top) {
                    RestIslandLeading()
                    Spacer()
                    RestIslandTrailing(state: state)
                }
                RestIslandCenter(state: state)
                RestIslandBottom(state: state)
            }
            .padding(20)
            .frame(width: deviceWidth - 20)
            .background(.black, in: .rect(cornerRadius: 44))
            .environment(\.colorScheme, .dark)
        }
        .padding(.vertical, 24)
        .frame(width: deviceWidth)
        .background(Wallpaper())
    }
}

// 45mm の Smart Stack のカードはおよそ 184 × 84pt。
private struct WatchSmartStackMock: View {
    let state: RestActivityAttributes.ContentState
    let isStale: Bool

    var body: some View {
        RestWatchView(state: state, isStale: isStale)
            .frame(width: 184, height: 84)
            .background(Color.black.opacity(0.85), in: .rect(cornerRadius: 20))
            .padding(16)
            .background(.black)
    }
}
