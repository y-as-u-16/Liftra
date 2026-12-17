import Foundation

extension WatchSnapshot.Session {
    /// まだ iPhone に反映されていない命令を重ねた、Watch に出す内容。
    /// 圏外で記録しても画面が次のセットに進むようにする。iPhone から新しい値が届けば、そちらで置き換わる。
    func applying(_ commands: [WatchCommand]) -> Self {
        commands
            .filter { $0.workoutID == workoutID }
            .reduce(WatchSessionProjection(session: self)) { $0.applying($1.action) }
            .session
    }
}

private struct WatchSessionProjection {
    let session: WatchSnapshot.Session
    /// 重ねた記録ごとの、記録する前の表示。取り消しで戻せるように新しい順に積む。
    var history: [WatchSnapshot.Session] = []

    func applying(_ action: WatchCommand.Action) -> Self {
        switch action {
        case .logSet(let exercise, _, let weightKg, _):
            logging(workoutExerciseID: exercise.workoutExerciseID, weightKg: weightKg)
        case .repeatLastSet:
            session.last.map { logging(workoutExerciseID: $0.workoutExerciseID, weightKg: nil) } ?? self
        case .undoLastSet:
            undoing()
        case .skipRest:
            WatchSessionProjection(session: session.replacing(rest: nil), history: history)
        case .extendRest:
            self
        }
    }

    private func logging(workoutExerciseID: UUID, weightKg: Double?) -> Self {
        let filledIndex = session.upcoming.firstIndex { $0.exercise.workoutExerciseID == workoutExerciseID }
        let filled = filledIndex.map { session.upcoming[$0] }
        let remaining = session.upcoming.enumerated().filter { $0.offset != filledIndex }.map(\.element)
        return WatchSessionProjection(
            session: session.replacing(
                upcoming: remaining.map { $0.carrying(weightKg, from: filled) },
                last: WatchSnapshot.LastSet(workoutExerciseID: workoutExerciseID, text: nil),
                rest: nil
            ),
            history: [session] + history
        )
    }

    /// iPhone に反映済みのセットの取り消しは、戻る先の予定を Watch が知らないため、返事が来るまで今の予定を残す。
    private func undoing() -> Self {
        guard let before = history.first else {
            return WatchSessionProjection(session: session.replacing(upcoming: session.upcoming, last: nil, rest: nil))
        }
        return WatchSessionProjection(session: before.replacing(rest: nil), history: Array(history.dropFirst()))
    }
}

private extension WatchSnapshot.UpcomingSet {
    /// 重さを変えて記録したら、同じ重さの残りの予定も変える。iPhone が保存するときの引き継ぎと揃える。
    /// 揃えないと、圏外で2セット目をそのまま記録したときに変える前の重さが残る。
    func carrying(_ newWeightKg: Double?, from filled: Self?) -> Self {
        guard let newWeightKg, let filled, filled.carriesWeight, carriesWeight,
              exercise == filled.exercise, weightKg == filled.weightKg else { return self }
        return WatchSnapshot.UpcomingSet(
            exercise: exercise,
            kind: kind,
            progressText: progressText,
            weightKg: newWeightKg,
            reps: reps,
            carriesWeight: carriesWeight,
            previousText: previousText
        )
    }
}

private extension WatchSnapshot.Session {
    func replacing(rest: WatchSnapshot.Rest?) -> Self {
        replacing(upcoming: upcoming, last: last, rest: rest)
    }

    func replacing(
        upcoming: [WatchSnapshot.UpcomingSet],
        last: WatchSnapshot.LastSet?,
        rest: WatchSnapshot.Rest?
    ) -> Self {
        WatchSnapshot.Session(
            workoutID: workoutID,
            title: title,
            upcoming: upcoming,
            doneText: doneText,
            last: last,
            rest: rest
        )
    }
}
