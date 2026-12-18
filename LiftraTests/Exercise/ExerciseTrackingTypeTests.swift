import Foundation
import SwiftData
import Testing
@testable import Liftra

/// 種目ごとの記録方式の切り替え（Issue #111）。
struct ExerciseTrackingTypeTests {
    private func makeRepository(builtIns: [Exercise], container: ModelContainer? = nil) throws -> SwiftDataExerciseRepository {
        SwiftDataExerciseRepository(
            modelContainer: try container ?? LiftraModelContainer.make(inMemory: true),
            builtIns: StubBuiltInExerciseSource(exercises: builtIns)
        )
    }

    @Test func 標準種目の記録方式を変えると再起動しても同梱データの値に戻らない() async throws {
        let container = try LiftraModelContainer.make(inMemory: true)
        let repository = try makeRepository(builtIns: [.pullUp, .pushUp], container: container)
        let pullUp = try #require(try await repository.all().first { $0.masterKey == Exercise.pullUp.masterKey })
        let pushUp = try #require(try await repository.all().first { $0.masterKey == Exercise.pushUp.masterKey })

        #expect(try await repository.setTrackingType(.repsOnly, id: pullUp.id))
        #expect(try await repository.setTrackingType(.weightAndReps, id: pushUp.id))

        let relaunched = try makeRepository(builtIns: [.pullUp, .pushUp], container: container)
        #expect(try await relaunched.find(id: pullUp.id)?.trackingType == .repsOnly)
        #expect(try await relaunched.find(id: pushUp.id)?.trackingType == .weightAndReps)
    }

    @Test func 初期値は同梱データの記録方式のまま() async throws {
        let repository = try makeRepository(builtIns: [.pullUp, .pushUp])

        let exercises = try await repository.all()

        #expect(exercises.first { $0.masterKey == Exercise.pullUp.masterKey }?.trackingType == .weightAndReps)
        #expect(exercises.first { $0.masterKey == Exercise.pushUp.masterKey }?.trackingType == .repsOnly)
    }

    @Test func 同じ記録方式や無い種目では変えなかったと返す() async throws {
        let repository = try makeRepository(builtIns: [.pushUp])
        let pushUp = try #require(try await repository.all().first)

        #expect(try await !repository.setTrackingType(.repsOnly, id: pushUp.id))
        #expect(try await !repository.setTrackingType(.weightAndReps, id: UUID()))
    }

    @Test func アシストや時間の種目は切り替えの対象にしない() async throws {
        let assisted = Exercise.fixture(ja: "アシスト懸垂", trackingType: .assistedWeightAndReps)
        let plank = Exercise.fixture(ja: "プランク", trackingType: .duration)
        let repository = InMemoryExerciseRepository(exercises: [assisted, plank, .pushUp])
        let useCase = SetExerciseTrackingTypeUseCase(repository: repository)

        #expect(try await !useCase.execute(.repsOnly, exerciseID: assisted.id))
        #expect(try await !useCase.execute(.weightAndReps, exerciseID: plank.id))
        #expect(try await !useCase.execute(.duration, exerciseID: Exercise.pushUp.id))
        #expect(try await useCase.execute(.weightAndReps, exerciseID: Exercise.pushUp.id))

        let stored = await repository.exercises
        #expect(stored.first { $0.id == assisted.id }?.trackingType == .assistedWeightAndReps)
        #expect(stored.first { $0.id == plank.id }?.trackingType == .duration)
        #expect(stored.first { $0.id == Exercise.pushUp.id }?.trackingType == .weightAndReps)
    }

    @Test func 記録方式を変えてもメモや部位は残る() {
        let exercise = Exercise.benchPress.with(note: "グリップ81cm")

        let changed = exercise.with(trackingType: .repsOnly)

        #expect(changed.trackingType == .repsOnly)
        #expect(changed.note == "グリップ81cm")
        #expect(changed.muscleTargets == exercise.muscleTargets)
        #expect(changed.id == exercise.id)
    }

    @Test func 自作の種目は選んだ記録方式で作られ既定は重量と回数() async throws {
        let repository = InMemoryExerciseRepository()
        let useCase = AddCustomExerciseUseCase(repository: repository, languageCode: "ja")

        let bodyweight = try await useCase.execute(name: "ディクラインプッシュアップ", trackingType: .repsOnly)
        let weighted = try await useCase.execute(name: "ケーブルフライ")

        #expect(bodyweight.exercise.trackingType == .repsOnly)
        #expect(weighted.exercise.trackingType == .weightAndReps)
    }

    @Test func 削除した自作の種目を作り直すと選んだ記録方式に合わせて戻る() async throws {
        let repository = try makeRepository(builtIns: [])
        let custom = Exercise.fixture(ja: "リングディップ", isCustom: true)
        _ = try await repository.insertUnlessDuplicate(custom)
        #expect(try await repository.setArchived(true, id: custom.id))

        let outcome = try await repository.insertUnlessDuplicate(
            Exercise.fixture(ja: "リングディップ", trackingType: .repsOnly, isCustom: true),
            musclesWereChosen: true,
            trackingTypeWasChosen: true
        )

        guard case .restored(let restored) = outcome else {
            Issue.record("作り直した種目が戻らなかった: \(outcome)")
            return
        }
        #expect(restored.id == custom.id)
        #expect(restored.trackingType == .repsOnly)
        #expect(try await repository.find(id: custom.id)?.trackingType == .repsOnly)
    }

    private func makeDependencies() throws -> AppDependencies {
        AppDependencies(
            container: try LiftraModelContainer.make(inMemory: true),
            goals: InMemoryTrainingGoalRepository(),
            builtIns: StubBuiltInExerciseSource(exercises: []),
            languageCode: "ja"
        )
    }

    @Test func 分割法から作り直しても回数のみが残る() async throws {
        let dependencies = try makeDependencies()
        let created = try await dependencies.addCustomExercise.execute(name: "リングディップ", trackingType: .repsOnly)
        #expect(try await dependencies.archiveExercise.archive(id: created.exercise.id))

        // 分割法の種目選びは記録方式を聞かずに作る。
        let added = try await dependencies.addCustomExercise.execute(name: "リングディップ", muscleGroup: .chest)

        #expect(added.wasRestored)
        #expect(added.exercise.id == created.exercise.id)
        #expect(added.exercise.trackingType == .repsOnly)
        #expect(try await dependencies.getExercises.all().first?.trackingType == .repsOnly)
    }

    @Test func 記録方式を選んで作り直すと選んだ方に合わせて戻る() async throws {
        let dependencies = try makeDependencies()
        let created = try await dependencies.addCustomExercise.execute(name: "リングディップ", trackingType: .repsOnly)
        #expect(try await dependencies.archiveExercise.archive(id: created.exercise.id))

        let added = try await dependencies.addCustomExercise.execute(name: "リングディップ", trackingType: .weightAndReps)

        #expect(added.wasRestored)
        #expect(added.exercise.trackingType == .weightAndReps)
    }

    @MainActor
    @Test func 種目タブで記録方式を保存すると一覧に反映し変更を知らせる() async throws {
        let dependencies = AppDependencies(
            container: try LiftraModelContainer.make(inMemory: true),
            goals: InMemoryTrainingGoalRepository(),
            builtIns: StubBuiltInExerciseSource(exercises: [.pullUp]),
            languageCode: "ja"
        )
        var changes = 0
        let viewModel = ExerciseLibraryViewModel(dependencies: dependencies, languageCode: "ja") { changes += 1 }
        await viewModel.load()
        let pullUp = try #require(viewModel.exercises.first)

        let outcome = await viewModel.saveTrackingType(.repsOnly, for: pullUp)

        #expect(outcome == .saved)
        #expect(viewModel.exercises.first?.trackingType == .repsOnly)
        #expect(changes == 1)
    }
}
