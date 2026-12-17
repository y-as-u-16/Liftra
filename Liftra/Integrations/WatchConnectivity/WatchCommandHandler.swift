import Foundation

/// Watch の命令を、画面や Siri と同じ UseCase で実行する（ARCHITECTURE.md #5）。
struct WatchCommandHandler: Sendable {
    private let logSet: LogCurrentExerciseSetUseCase
    private let repeatLastSet: RepeatLastSetUseCase
    private let undoLastSet: UndoLastSetUseCase
    private let restTimer: RestTimerUseCase
    private let now: @Sendable () -> Date

    init(_ dependencies: AppDependencies) {
        logSet = dependencies.logCurrentExerciseSet
        repeatLastSet = dependencies.repeatLastSet
        undoLastSet = dependencies.undoLastSet
        restTimer = dependencies.restTimer
        now = dependencies.now
    }

    func execute(_ command: WatchCommand) async throws {
        // Watch の時計が進んでいても、未来の時刻で記録しない。
        let operation = RemoteOperation(workoutID: command.workoutID, issuedAt: min(command.issuedAt, now()))
        switch command.action {
        case .logSet(let exercise, let kind, let weightKg, let reps):
            _ = try await logSet.execute(
                input: SetInput(
                    weightKg: weightKg,
                    reps: reps,
                    setType: SetType(rawValue: kind) ?? .normal,
                    source: .appleWatch
                ),
                target: ExerciseTarget(
                    workoutExerciseID: exercise.workoutExerciseID,
                    exerciseID: exercise.exerciseID,
                    name: exercise.name
                ),
                operation: operation
            )
        case .repeatLastSet:
            _ = try await repeatLastSet.execute(source: .appleWatch, operation: operation)
        case .undoLastSet:
            _ = try await undoLastSet.execute(operation: operation)
        case .skipRest:
            do {
                _ = try await restTimer.skip(operation: operation)
            } catch WorkoutError.noRestTimer {
                // 送っている間に休憩が終わっただけで、望んだ状態になっている。
            }
        case .extendRest:
            _ = try await restTimer.extend(operation: operation)
        }
    }
}
