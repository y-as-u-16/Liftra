import Foundation
import Synchronization
@testable import Liftra

/// ヘルスケアの代わり。許可の画面で利用者が何を選ぶかを grantsSave で決める。
/// 本物と同じく、許可の画面は最初の1回しか出ず、2回目以降の requestAccess では許可が変わらない。
final class InMemoryHealthDataRepository: HealthDataRepository {
    struct State {
        var status: HealthAccessStatus
        var composition: BodyComposition
        var grantsSave: Bool
        var canSave = false
        var requestCount = 0
        var saved: [Workout] = []
        var requestError: (any Error)?
        var saveError: (any Error)?
        var readError: (any Error)?
    }

    private let state: Mutex<State>

    init(
        status: HealthAccessStatus = .notRequested,
        composition: BodyComposition = .empty,
        grantsSave: Bool = true,
        canSave: Bool = false
    ) {
        precondition(status == .requested || !canSave, "許可を求める前に書き込みが許されていることはない")
        state = Mutex(State(status: status, composition: composition, grantsSave: grantsSave, canSave: canSave))
    }

    var savedWorkouts: [Workout] { state.withLock { $0.saved } }
    var requestCount: Int { state.withLock { $0.requestCount } }

    func failRequests(with error: any Error) {
        state.withLock { $0.requestError = error }
    }

    func failSaves(with error: (any Error)?) {
        state.withLock { $0.saveError = error }
    }

    func failReads(with error: (any Error)?) {
        state.withLock { $0.readError = error }
    }

    func setComposition(_ composition: BodyComposition) {
        state.withLock { $0.composition = composition }
    }

    /// 利用者がヘルスケアアプリで書き込みを取り消した。
    func revokeSave() {
        state.withLock { $0.canSave = false }
    }

    func accessStatus() async -> HealthAccessStatus {
        state.withLock { $0.status }
    }

    func requestAccess() async throws {
        try state.withLock { state in
            state.requestCount += 1
            if let error = state.requestError { throw error }
            guard state.status == .notRequested else { return }
            state.status = .requested
            state.canSave = state.grantsSave
        }
    }

    func canSaveWorkouts() -> Bool {
        state.withLock { $0.canSave }
    }

    func latestBodyComposition() async throws -> BodyComposition {
        try state.withLock { state in
            if let error = state.readError { throw error }
            return state.composition
        }
    }

    func saveWorkout(_ workout: Workout) async throws {
        try state.withLock { state in
            if let error = state.saveError { throw error }
            guard !state.saved.contains(where: { $0.id == workout.id }) else { return }
            state.saved.append(workout)
        }
    }
}

struct HealthTestError: Error {}
