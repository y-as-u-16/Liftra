import Foundation

/// 実施中のトレーニングから、Watch に送る表示内容を組み立てる。
/// 文言は iPhone の言語で組み立ててから送る（docs/watch.md 2章）。
enum WatchSnapshotBuilder {
    /// - Parameter previous: 種目ごとの、前回のトレーニングでの記録。分からない種目は入れなくてよい。
    static func snapshot(
        for workout: Workout?,
        previous: [UUID: PreviousRecord],
        receipts: [WatchReceipt] = [],
        now: Date
    ) -> WatchSnapshot {
        guard let workout, workout.isInProgress else {
            return WatchSnapshot(sentAt: now, session: nil, receipts: receipts)
        }
        let rest = workout.rest.flatMap { rest in
            rest.isRunning(at: now) ? WatchSnapshot.Rest(startedAt: rest.startedAt, endsAt: rest.endsAt) : nil
        }
        return WatchSnapshot(
            sentAt: now,
            session: WatchSnapshot.Session(
                workoutID: workout.id,
                title: workout.name,
                upcoming: upcomingExercises(of: workout).flatMap { upcomingSets(of: $0, previous: previous[$0.exerciseID]) },
                doneText: String(localized: RestMessages.done(workout)),
                last: workout.lastCompletedSet.flatMap(lastSet),
                rest: rest
            ),
            receipts: receipts
        )
    }

    static func nextExercise(of workout: Workout) -> WorkoutExercise? {
        upcomingExercises(of: workout).first
    }

    /// 予定のセットが残っている種目を、`Workout.nextSet` と同じく今の種目を先にして並べる。
    private static func upcomingExercises(of workout: Workout) -> [WorkoutExercise] {
        let ordered = workout.exercises.sorted { $0.sortOrder < $1.sortOrder }
        let active = ordered.filter { $0.id == workout.activeExerciseID }
        let others = ordered.filter { $0.id != workout.activeExerciseID }
        return (active + others).filter { $0.sets.contains { $0.completedAt == nil } }
    }

    private static func upcomingSets(of exercise: WorkoutExercise, previous: PreviousRecord?) -> [WatchSnapshot.UpcomingSet] {
        let sets = exercise.sets.sorted { $0.sortOrder < $1.sortOrder }
        let working = sets.filter { $0.setType != .warmup }
        return sets.enumerated().filter { $0.element.completedAt == nil }.map { index, set in
            let isWarmup = set.setType == .warmup
            // 表の「前回」列と同じく、ウォームアップと本番を分けて同じ順番同士で突き合わせる。
            let ordinal = sets.prefix(index).filter { ($0.setType == .warmup) == isWarmup }.count
            let previousSet = previous?.matchingSet(type: set.setType, ordinal: ordinal)
            return WatchSnapshot.UpcomingSet(
                setID: set.id,
                exercise: WatchExercise(
                    workoutExerciseID: exercise.id,
                    exerciseID: exercise.exerciseID,
                    name: exercise.exerciseName
                ),
                kind: set.setType.rawValue,
                progressText: String(localized: isWarmup
                    ? RestMessages.warmup
                    : RestMessages.setNumber(ordinal + 1, of: working.count)),
                weightKg: set.weightKg ?? previousSet?.weightKg,
                reps: set.reps ?? previousSet?.reps,
                carriesWeight: set.setType.carriesWeightForward && set.weightKg != nil,
                previousText: previousSet.flatMap(previousText)
            )
        }
    }

    private static func lastSet(_ logged: LoggedSet) -> WatchSnapshot.LastSet? {
        guard let recordedAt = logged.set.completedAt else { return nil }
        return WatchSnapshot.LastSet(
            exercise: WatchExercise(
                workoutExerciseID: logged.workoutExerciseID,
                exerciseID: logged.exerciseID,
                name: logged.exerciseName
            ),
            kind: logged.set.setType.rawValue,
            weightKg: logged.set.weightKg,
            reps: logged.set.reps,
            recordedAt: recordedAt,
            text: "\(logged.exerciseName) \(String(localized: SetMessages.summary(logged.set)))"
        )
    }

    private static func previousText(_ set: WorkoutSet) -> String? {
        guard let weight = set.weightKg, let reps = set.reps else { return nil }
        return String(localized: SetMessages.previous(weightKg: weight, reps: reps))
    }
}
