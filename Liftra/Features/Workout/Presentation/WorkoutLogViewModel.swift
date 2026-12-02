import Foundation
import Observation

@MainActor
@Observable
final class WorkoutLogViewModel {
    static let recentLimit = 20

    private(set) var recentSets: [WorkoutSet] = []
    private(set) var exercises: [Exercise] = []
    private(set) var isBusy = false
    var selectedExerciseID: UUID?
    var weightText = ""
    var repsText = ""
    var customExerciseName = ""
    var errorMessage: LocalizedStringResource?

    private let dependencies: AppDependencies
    private let languageCode: String
    private let onExercisesChanged: () -> Void
    private var hasSyncedShortcuts = false

    init(
        dependencies: AppDependencies,
        languageCode: String = AppLanguage.currentCode,
        onExercisesChanged: @escaping () -> Void = {}
    ) {
        self.dependencies = dependencies
        self.languageCode = languageCode
        self.onExercisesChanged = onExercisesChanged
    }

    func displayName(of exercise: Exercise) -> String {
        exercise.displayName(languageCode: languageCode)
    }

    func load() async {
        await perform {
            exercises = try await dependencies.getExercises.all()
            recentSets = try await dependencies.getRecentSets.execute(limit: Self.recentLimit)
            prefillIfNothingChosen()
            // アップデートで標準種目が増えたときも、Siri が新しい種目名を覚えるようにする。
            if !hasSyncedShortcuts {
                hasSyncedShortcuts = true
                onExercisesChanged()
            }
        }
    }

    func logSet() async {
        guard let exerciseID = selectedExerciseID else {
            errorMessage = "Choose an exercise."
            return
        }
        guard let weight = Double(weightText.replacingOccurrences(of: ",", with: ".")),
              let reps = Int(repsText) else {
            errorMessage = "Enter the weight and reps as numbers."
            return
        }
        await perform {
            _ = try await dependencies.logSet.execute(
                exerciseID: exerciseID,
                weightKg: weight,
                reps: reps,
                source: .manual
            )
            recentSets = try await dependencies.getRecentSets.execute(limit: Self.recentLimit)
        }
    }

    func undoLastSet() async {
        await perform {
            _ = try await dependencies.undoLastSet.execute()
            recentSets = try await dependencies.getRecentSets.execute(limit: Self.recentLimit)
        }
    }

    func addCustomExercise() async {
        await perform {
            let added = try await dependencies.addCustomExercise.execute(name: customExerciseName)
            customExerciseName = ""
            exercises = try await dependencies.getExercises.all()
            selectedExerciseID = added.id
            onExercisesChanged()
        }
    }

    // 設計書 3.3「前回の重量・回数を自動入力」。前面に戻るたびに load() が走るため、
    // 利用者がすでに種目を選んでいるときは上書きしない。
    private func prefillIfNothingChosen() {
        guard selectedExerciseID == nil else { return }
        guard let latest = recentSets.first else {
            selectedExerciseID = exercises.first?.id
            return
        }
        selectedExerciseID = latest.exerciseID
        weightText = SetMessages.weightText(latest.weightKg)
        repsText = String(latest.reps)
    }

    // 処理中の再入を断る。ボタンの連打で同じセットが二重に記録されるのを防ぐ。
    private func perform(_ operation: () async throws -> Void) async {
        guard !isBusy else { return }
        isBusy = true
        defer { isBusy = false }
        do {
            try await operation()
        } catch {
            errorMessage = ErrorMessages.message(for: error)
        }
    }
}
