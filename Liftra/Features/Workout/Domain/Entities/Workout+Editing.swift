import Foundation

/// 記録画面の表で行う編集（設計書 3.3）。どれも実施中トレーニングへの1操作として適用する。
enum WorkoutEdit: Equatable, Sendable {
    case addSet(workoutExerciseID: UUID)
    case updateSet(setID: UUID, weightKg: Double?, reps: Int?)
    /// 重量を空けて自重にする。updateSet の空欄は打ち直し途中のこともあるため、後ろの予定へ引き継ぐのはこちらだけ（#111）。
    case useBodyweight(setID: UUID, reps: Int?)
    case completeSet(setID: UUID, weightKg: Double?, reps: Int, source: RecordSource)
    case uncompleteSet(setID: UUID)
    case setType(setID: UUID, type: SetType)
    case removeSet(setID: UUID)
    case removeExercise(workoutExerciseID: UUID)
    case moveExercise(workoutExerciseID: UUID, offset: Int)
    case moveExerciseToNext(workoutExerciseID: UUID)
    case moveExerciseToLast(workoutExerciseID: UUID)
    case selectExercise(workoutExerciseID: UUID)
    /// 進行中の休憩には効かせず、次のセットの後から使う。
    case setRestSeconds(workoutExerciseID: UUID, seconds: Int)
    /// その日のメモ（#134）。空なら消す。
    case setExerciseNote(workoutExerciseID: UUID, text: String)
}

extension Workout {
    func applying(_ edit: WorkoutEdit, previous: PreviousRecord? = nil, at date: Date) throws -> Workout {
        guard isInProgress else { throw WorkoutError.noActiveWorkout }

        switch edit {
        case .addSet(let workoutExerciseID):
            return try addingPlannedSet(to: workoutExerciseID, previous: previous)
        case .updateSet(let setID, let weightKg, let reps):
            return try updatingValues(of: setID, weightKg: weightKg, reps: reps, carriesEmptyWeight: false)
        case .useBodyweight(let setID, let reps):
            return try updatingValues(of: setID, weightKg: nil, reps: reps, carriesEmptyWeight: true)
        case .completeSet(let setID, let weightKg, let reps, let source):
            let input = try SetInput(weightKg: weightKg, reps: reps, source: source).validated()
            let original = locate(setID).map { exercises[$0.exercise].sets[$0.set] }
            let wasCompleted = original?.completedAt != nil
            var completed = try updatingSet(setID, activates: true) { set in
                set.weightKg = input.weightKg
                set.reps = input.reps
                set.source = input.source
                set.completedAt = date
            }
            // 完了済みのセットを直しただけなら、進行中の休憩をやり直さず、他のセットの予定も変えない。
            guard !wasCompleted, let original else { return completed }
            completed = completed.carryingForward(weightKg: input.weightKg, from: original)
            if let exercise = completed.activeExercise {
                completed.rest = Self.rest(after: exercise, at: date)
            }
            return completed
        case .uncompleteSet(let setID):
            return try updatingSet(setID) { $0.completedAt = nil }.clearingRest(ifItBelongsTo: setID, in: self)
        case .setType(let setID, let type):
            return try updatingSet(setID) { $0.setType = type }
        case .removeSet(let setID):
            return try removingSet(setID).clearingRest(ifItBelongsTo: setID, in: self)
        case .removeExercise(let workoutExerciseID):
            return try removingExercise(workoutExerciseID)
        case .moveExercise(let workoutExerciseID, let offset):
            return try movingExercise(workoutExerciseID, by: offset)
        case .moveExerciseToNext(let workoutExerciseID):
            return try movingToNext(workoutExerciseID)
        case .moveExerciseToLast(let workoutExerciseID):
            return try movingToLast(workoutExerciseID)
        case .selectExercise(let workoutExerciseID):
            guard exercises.contains(where: { $0.id == workoutExerciseID }) else { throw WorkoutError.exerciseNotFound }
            var updated = self
            updated.activeExerciseID = workoutExerciseID
            return updated
        case .setRestSeconds(let workoutExerciseID, let seconds):
            guard RestTimer.allowedSeconds.contains(seconds) else { throw WorkoutError.invalidRestSeconds }
            guard let index = exercises.firstIndex(where: { $0.id == workoutExerciseID }) else { throw WorkoutError.exerciseNotFound }
            var updated = self
            updated.exercises[index].restSeconds = seconds
            return updated
        case .setExerciseNote(let workoutExerciseID, let text):
            guard let index = exercises.firstIndex(where: { $0.id == workoutExerciseID }) else { throw WorkoutError.exerciseNotFound }
            var updated = self
            updated.exercises[index].note = Exercise.normalizedNote(text, replacing: updated.exercises[index].note)
            return updated
        }
    }

    /// 終えると、完了したセットの無い種目はメモごと消える（finished）。
    var losesNotesOnFinish: Bool {
        exercises.contains { $0.note != nil && $0.completedSets.isEmpty }
    }

    /// ルーティンからトレーニングを始める。種目と予定のセットを写し取る（設計書 7.6）。
    /// 予定の値は、前回記録の同じ順番のセット → ルーティンの目標値 の順に使う（設計書 8.2）。
    static func start(
        routine: Routine,
        exercises catalog: [Exercise],
        previousRecords: [UUID: PreviousRecord],
        languageCode: String,
        at date: Date
    ) -> Workout {
        var workout = Workout.start(name: routine.name, at: date, routineID: routine.id)
        workout.exercises = routine.exercises
            .sorted { $0.sortOrder < $1.sortOrder }
            .compactMap { planned -> (RoutineExercise, Exercise)? in
                catalog.first { $0.id == planned.exerciseID }.map { (planned, $0) }
            }
            .enumerated()
            .map { index, pair in
                let (planned, exercise) = pair
                let previous = previousRecords[exercise.id]
                return WorkoutExercise(
                    id: UUID(),
                    exerciseID: exercise.id,
                    exerciseName: exercise.displayName(languageCode: languageCode),
                    sortOrder: index,
                    restSeconds: planned.restSeconds ?? exercise.defaultRestSeconds ?? defaultRestSeconds,
                    note: nil,
                    sets: (0..<planned.setCount).map { setIndex in
                        let suggestion = previous?.matchingSet(type: .normal, ordinal: setIndex)
                        return WorkoutSet(
                            id: UUID(),
                            sortOrder: setIndex,
                            weightKg: suggestion?.weightKg ?? planned.targetWeightKg,
                            reps: suggestion?.reps ?? planned.targetReps,
                            durationSeconds: nil,
                            setType: .normal,
                            completedAt: nil,
                            source: .manual
                        )
                    }
                )
            }
        workout.activeExerciseID = workout.exercises.first?.id
        return workout
    }

    func addingPlannedSet(to workoutExerciseID: UUID, previous: PreviousRecord?) throws -> Workout {
        guard let index = exercises.firstIndex(where: { $0.id == workoutExerciseID }) else {
            throw WorkoutError.exerciseNotFound
        }
        let current = exercises[index].sets
        let working = current.filter { $0.setType != .warmup }
        // 足すのは本番のセット。今日の重さが前回と同じなら前回の同じ順番の値、変えていれば今日の直前の本番セットの値を入れる。
        let lastWorking = working.last
        // 今日すでに自重で記録していれば、未入力の予定と区別して自重を引き継ぐ。前回の荷重を入れない（#111）。
        let loggedBodyweight = working.last { $0.completedAt != nil }.map { $0.weightKg == nil } ?? false
        let followsPrevious = !loggedBodyweight && (lastWorking?.weightKg == nil
            || lastWorking?.weightKg == previous?.matchingSet(type: .normal, ordinal: working.count - 1)?.weightKg)
        let fromPrevious = followsPrevious ? previous?.matchingSet(type: .normal, ordinal: working.count) : nil
        let suggestion = fromPrevious ?? lastWorking ?? current.last
        var updated = self
        updated.exercises[index].sets.append(
            WorkoutSet(
                id: UUID(),
                sortOrder: current.count,
                weightKg: suggestion?.weightKg,
                reps: suggestion?.reps,
                durationSeconds: nil,
                setType: .normal,
                completedAt: nil,
                source: .manual
            )
        )
        updated.activeExerciseID = workoutExerciseID
        return updated
    }

    private func updatingValues(of setID: UUID, weightKg: Double?, reps: Int?, carriesEmptyWeight: Bool) throws -> Workout {
        try Self.validateDraft(weightKg: weightKg, reps: reps)
        let original = locate(setID).map { exercises[$0.exercise].sets[$0.set] }
        // 回数の無い記録は壊れているため、完了済みのセットの回数は空にさせない。重量の空は自重（#111）。
        if original?.completedAt != nil, reps == nil { throw WorkoutError.invalidReps }
        let updated = try updatingSet(setID) { set in
            set.weightKg = weightKg
            set.reps = reps
        }
        // 記録する前に提案や表で重さを変えたら、それが今日の重さ。完了時には予定と同じ値になって
        // 差が見えなくなるため、変えた時点で後ろのセットにも引き継ぐ。
        guard let original, original.completedAt == nil, weightKg != nil || carriesEmptyWeight else { return updated }
        return updated.carryingForward(weightKg: weightKg, from: original)
    }

    private func updatingSet(_ setID: UUID, activates: Bool = false, _ change: (inout WorkoutSet) -> Void) throws -> Workout {
        guard let location = locate(setID) else { throw WorkoutError.setNotFound }
        var updated = self
        change(&updated.exercises[location.exercise].sets[location.set])
        if activates {
            updated.activeExerciseID = exercises[location.exercise].id
        }
        return updated
    }

    private func removingSet(_ setID: UUID) throws -> Workout {
        guard let location = locate(setID) else { throw WorkoutError.setNotFound }
        var updated = self
        let remaining = exercises[location.exercise].sets.filter { $0.id != setID }
        updated.exercises[location.exercise].sets = Self.renumbered(remaining)
        return updated
    }

    private func removingExercise(_ workoutExerciseID: UUID) throws -> Workout {
        guard exercises.contains(where: { $0.id == workoutExerciseID }) else { throw WorkoutError.exerciseNotFound }
        var updated = self
        let ordered = orderedExercises
        let removedIndex = ordered.firstIndex { $0.id == workoutExerciseID } ?? 0
        updated.exercises = Self.reordered(ordered.filter { $0.id != workoutExerciseID })
        // 消した種目の休憩が残ると、通知やロック画面が存在しない種目を指し続ける。
        if rest?.workoutExerciseID == workoutExerciseID {
            updated.rest = nil
        }
        if activeExerciseID == workoutExerciseID {
            // 消した位置に繰り上がった隣の種目を今の種目にする（最後を消したら一つ前）。
            let next = min(removedIndex, updated.exercises.count - 1)
            updated.activeExerciseID = next >= 0 ? updated.exercises[next].id : nil
        }
        return updated
    }

    private func movingExercise(_ workoutExerciseID: UUID, by offset: Int) throws -> Workout {
        var ordered = orderedExercises
        guard let from = ordered.firstIndex(where: { $0.id == workoutExerciseID }) else {
            throw WorkoutError.exerciseNotFound
        }
        let to = min(max(from + offset, 0), ordered.count - 1)
        ordered.insert(ordered.remove(at: from), at: to)
        var updated = self
        updated.exercises = Self.reordered(ordered)
        return updated
    }

    private func locate(_ setID: UUID) -> (exercise: Int, set: Int)? {
        for (exerciseIndex, exercise) in exercises.enumerated() {
            if let setIndex = exercise.sets.firstIndex(where: { $0.id == setID }) {
                return (exerciseIndex, setIndex)
            }
        }
        return nil
    }

    /// 入力途中の値の検証。空は許すが、入っている値は記録できる範囲に収める。
    private static func validateDraft(weightKg: Double?, reps: Int?) throws {
        if let weightKg, !SetInput.weightRange.contains(weightKg) { throw WorkoutError.invalidWeight }
        if let reps, !SetInput.repsRange.contains(reps) { throw WorkoutError.invalidReps }
    }
}

extension Workout {
    /// 今日の重量（nil は自重。#111）を、予定が同じ重さの後ろの本番セットへ引き継ぐ。
    /// ピラミッドのように重さを変えた予定は崩さず、自重の日に前回の荷重が残って記録されるのも防ぐ。
    func carryingForward(weightKg: Double?, from original: WorkoutSet) -> Workout {
        guard original.setType.carriesWeightForward,
              let planned = original.weightKg, planned != weightKg,
              let exerciseIndex = exercises.firstIndex(where: { $0.sets.contains { $0.id == original.id } }) else {
            return self
        }
        var updated = self
        updated.exercises[exerciseIndex].sets = exercises[exerciseIndex].sets.map { set in
            guard set.sortOrder > original.sortOrder,
                  set.completedAt == nil,
                  set.setType.carriesWeightForward,
                  set.weightKg == planned else { return set }
            var carried = set
            carried.weightKg = weightKg
            return carried
        }
        return updated
    }
}

private extension Workout {
    /// 休憩のもとになった種目のセットを取り消した・消したら、その休憩を止める。
    func clearingRest(ifItBelongsTo setID: UUID, in original: Workout) -> Workout {
        guard let rest,
              let exercise = original.exercises.first(where: { $0.sets.contains { $0.id == setID } }),
              exercise.id == rest.workoutExerciseID else { return self }
        var updated = self
        updated.rest = nil
        return updated
    }
}

extension SetType {
    /// ウォームアップとドロップセットは本番より軽く組むものなので、重さを受け渡ししない。
    var carriesWeightForward: Bool {
        self == .normal || self == .failure
    }
}
