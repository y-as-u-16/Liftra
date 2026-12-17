import Foundation

extension WatchSnapshot.Session {
    /// まだ iPhone に反映されていない命令を重ねた、Watch に出す内容。
    /// 圏外で記録しても画面が次のセットに進むようにする。iPhone から新しい値が届けば、そちらで置き換わる。
    func applying(_ commands: [WatchCommand]) -> Self {
        commands
            .filter { $0.workoutID == workoutID }
            .reduce(WatchSessionProjection(session: self)) { $0.applying($1) }
            .session
    }
}

private struct WatchSessionProjection {
    let session: WatchSnapshot.Session
    /// 重ねた記録ごとの、記録する前の表示。取り消しで戻せるように新しい順に積む。
    var history: [WatchSnapshot.Session] = []

    func applying(_ command: WatchCommand) -> Self {
        switch command.action {
        case .logSet(let exercise, let kind, let weightKg, let reps):
            logging(WatchSnapshot.LastSet(
                exercise: exercise, kind: kind, weightKg: weightKg, reps: reps, recordedAt: command.issuedAt, text: nil
            ))
        case .undoSet(let recordedAt):
            undoing(recordedAt: recordedAt)
        case .skipRest:
            WatchSessionProjection(session: session.replacing(rest: nil), history: history)
        case .extendRest:
            self
        }
    }

    private func logging(_ logged: WatchSnapshot.LastSet) -> Self {
        // iPhone と同じく、同じ種類の予定を優先して埋める。
        let planned = session.upcoming.indices.filter {
            session.upcoming[$0].exercise.workoutExerciseID == logged.exercise.workoutExerciseID
        }
        let filledIndex = planned.first { session.upcoming[$0].kind == logged.kind } ?? planned.first
        let filled = filledIndex.map { session.upcoming[$0] }
        let remaining = session.upcoming.enumerated().compactMap { index, next -> WatchSnapshot.UpcomingSet? in
            guard let filledIndex, let filled else { return next }
            if index == filledIndex { return nil }
            return index > filledIndex ? next.carrying(logged, from: filled) : next
        }
        return WatchSessionProjection(
            session: session.replacing(upcoming: remaining, last: logged, rest: nil),
            history: [session] + history
        )
    }

    /// iPhone に反映済みのセットの取り消しは、戻る先の予定を Watch が知らないため、返事が来るまで今の予定を残す。
    private func undoing(recordedAt: Date) -> Self {
        // 送っている間に iPhone で別のセットを記録した。取り消すのはそのセットではない。
        guard let last = session.last, last.isRecorded(at: recordedAt) else { return self }
        guard let before = history.first else {
            return WatchSessionProjection(session: session.replacing(upcoming: session.upcoming, last: nil, rest: nil))
        }
        return WatchSessionProjection(session: before.replacing(rest: nil), history: Array(history.dropFirst()))
    }
}

private extension WatchSnapshot.UpcomingSet {
    /// 重さを変えて記録したら、同じ重さの残りの予定も変える。iPhone が保存するときの引き継ぎと揃える。
    /// 揃えないと、圏外で2セット目をそのまま記録したときに変える前の重さが残る。
    func carrying(_ logged: WatchSnapshot.LastSet, from filled: Self) -> Self {
        guard filled.carriesWeight, carriesWeight, logged.kind == filled.kind,
              exercise.workoutExerciseID == filled.exercise.workoutExerciseID, weightKg == filled.weightKg else { return self }
        return WatchSnapshot.UpcomingSet(
            setID: setID,
            exercise: exercise,
            kind: kind,
            progressText: progressText,
            weightKg: logged.weightKg,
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
