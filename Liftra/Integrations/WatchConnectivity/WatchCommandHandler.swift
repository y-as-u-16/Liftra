import Foundation

/// Watch の命令を、画面や Siri と同じ UseCase で実行する（ARCHITECTURE.md #5）。
struct WatchCommandHandler: Sendable {
    private let logSet: LogCurrentExerciseSetUseCase
    private let undoLastSet: UndoLastSetUseCase
    private let restTimer: RestTimerUseCase

    init(_ dependencies: AppDependencies) {
        logSet = dependencies.logCurrentExerciseSet
        undoLastSet = dependencies.undoLastSet
        restTimer = dependencies.restTimer
    }

    func execute(_ command: WatchCommand) async throws {
        // Watch の時計は iPhone と同期している。ここで時刻を直すと、再送のたびに変わって重複や取り消しの対象を見失う。
        let operation = RemoteOperation(workoutID: command.workoutID, issuedAt: command.issuedAt)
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
        case .undoSet(let recordedAt):
            do {
                _ = try await undoLastSet.execute(recordedAt: recordedAt, operation: operation)
            } catch WorkoutError.noSetToUndo {
                // 届く前に iPhone で取り消したか、同じ命令の再送。どちらも望んだ状態になっている。
            }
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
