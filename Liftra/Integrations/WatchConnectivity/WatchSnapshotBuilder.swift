import Foundation

/// 実施中のトレーニングから、Watch に送る表示内容を組み立てる。
/// 文言は iPhone の言語で組み立ててから送る（docs/watch.md 2章）。
enum WatchSnapshotBuilder {
    /// - Parameter previous: 次のセットの種目の、前回のトレーニングでの記録。
    static func snapshot(for workout: Workout?, previous: PreviousRecord?, now: Date) -> WatchSnapshot {
        guard let workout, workout.isInProgress else {
            return WatchSnapshot(sentAt: now, session: nil)
        }
        let next = workout.nextSet
        let rest = workout.rest.flatMap { rest in
            rest.isRunning(at: now) ? WatchSnapshot.Rest(startedAt: rest.startedAt, endsAt: rest.endsAt) : nil
        }
        return WatchSnapshot(
            sentAt: now,
            session: WatchSnapshot.Session(
                title: workout.name,
                exerciseName: next?.exerciseName,
                progressText: String(localized: RestMessages.progress(workout)),
                nextSetText: next.flatMap { setText($0.set) },
                previousText: previousSet(of: workout, in: previous).flatMap(previousText),
                rest: rest
            )
        )
    }

    /// 次のセットと同じ種類・同じ順番の、前回のセット。表の「前回」列と同じ突き合わせ方をする。
    static func previousSet(of workout: Workout, in record: PreviousRecord?) -> WorkoutSet? {
        guard let record, let next = workout.nextSet,
              let exercise = nextExercise(of: workout) else { return nil }
        let sets = exercise.sets.sorted { $0.sortOrder < $1.sortOrder }
        guard let index = sets.firstIndex(where: { $0.id == next.set.id }) else { return nil }
        let isWarmup = next.set.setType == .warmup
        let ordinal = sets.prefix(index).filter { ($0.setType == .warmup) == isWarmup }.count
        return record.matchingSet(type: next.set.setType, ordinal: ordinal)
    }

    static func nextExercise(of workout: Workout) -> WorkoutExercise? {
        guard let id = workout.nextSet?.set.id else { return nil }
        return workout.exercises.first { $0.sets.contains { $0.id == id } }
    }

    private static func setText(_ set: WorkoutSet) -> String? {
        guard set.weightKg != nil, set.reps != nil else { return nil }
        return String(localized: SetMessages.summary(set))
    }

    private static func previousText(_ set: WorkoutSet) -> String? {
        guard let weight = set.weightKg, let reps = set.reps else { return nil }
        return String(localized: SetMessages.previous(weightKg: weight, reps: reps))
    }
}
