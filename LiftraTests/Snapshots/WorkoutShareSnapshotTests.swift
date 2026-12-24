import Foundation
import Testing
import UIKit
@testable import Liftra

// 共有する画像を PNG に書き出して目で確かめる。使い方は RestLiveActivitySnapshotTests と同じ。
private let snapshotDirectory = ProcessInfo.processInfo.environment["LIFTRA_SNAPSHOT_DIR"].flatMap { $0.isEmpty ? nil : $0 }

@MainActor
@Suite(.enabled(if: snapshotDirectory != nil))
struct WorkoutShareSnapshotTests {
    private typealias Plan = [(key: String, sets: [(Double?, Int)])]

    private static let catalog = (try? BundledExerciseCatalog().load()) ?? []
    private static let language = AppLanguage.currentCode

    private func workout(name: String, startedAt: Date, plan: [(Exercise, [(Double?, Int)])]) throws -> Workout {
        var workout = Workout.start(name: name, at: startedAt)
        var clock = startedAt
        for (exercise, sets) in plan {
            for (weight, reps) in sets {
                clock = clock.addingTimeInterval(200)
                (workout, _) = try workout.loggingSet(
                    SetInput(weightKg: weight, reps: reps, source: .manual), for: exercise, languageCode: Self.language, at: clock
                )
            }
        }
        return try workout.finished(at: clock.addingTimeInterval(200))
    }

    private func exercises(_ plan: Plan) throws -> [(Exercise, [(Double?, Int)])] {
        try plan.map { item in (try #require(Self.catalog.first { $0.masterKey == item.key }), item.sets) }
    }

    private func write(_ plan: [(Exercise, [(Double?, Int)])], name: String, history: [Workout] = [], file: String) throws {
        let workout = try workout(name: name, startedAt: FixedClock.date, plan: plan)
        let share = WorkoutShare(workout: workout, history: history, exercises: Self.catalog)
        let directory = URL(filePath: try #require(snapshotDirectory))
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        for format in WorkoutShareFormat.allCases {
            let image = try #require(WorkoutShareViewModel.renderCard(share, format: format))
            try #require(image.pngData()).write(to: directory.appending(path: "131-\(Self.language)-\(file)-\(format).png"))
        }
    }

    private static let push: Plan = [
        ("barbell_bench_press", [(80, 8), (82.5, 8), (80, 8), (80, 7)]),
        ("incline_dumbbell_press", [(28, 10), (28, 9), (26, 10)]),
        ("overhead_press", [(42.5, 8), (42.5, 7), (40, 8)]),
        ("side_raise", [(10, 15), (10, 15), (10, 12), (10, 12)]),
        ("dips", [(nil, 12), (nil, 10), (10, 8)]),
    ]

    @Test func いつもの日() throws {
        let plan = try exercises(Self.push)
        let earlier = try workout(name: "", startedAt: FixedClock.date.addingTimeInterval(-86_400), plan: [(plan[0].0, [(80, 8)])])
        try write(plan, name: String(localized: "Chest Day"), history: [earlier], file: "normal")
    }

    @Test func 種目が多く名前も長い日() throws {
        let long = Exercise.fixture(ja: "インクラインダンベルベンチプレス（片手ずつ・ゆっくり）", en: "Single-Arm Incline Dumbbell Bench Press (Slow)")
        let many = Self.catalog.filter { $0.trackingType == .weightAndReps }.prefix(11).map { ($0, [(102.5, 12), (100, 12), (100, 12)] as [(Double?, Int)]) }
        try write([(long, [(102.5, 10)])] + many, name: "胸と背中と肩と腕と脚をぜんぶやる長い名前の日ですよこれは", file: "many")
    }

    @Test func 自重だけの日() throws {
        try write(try exercises([("push_up", [(nil, 20), (nil, 18)]), ("pull_up", [(nil, 8), (nil, 6)])]), name: String(localized: "Workout"), file: "bodyweight")
    }

    @Test func 部位の分からない日() throws {
        let custom = (1...3).map { Exercise.fixture(ja: "種目\($0)", en: "Exercise \($0)") }
        try write(custom.map { ($0, [(20, 10)]) }, name: String(localized: "Workout"), file: "no-muscle")
    }
}
