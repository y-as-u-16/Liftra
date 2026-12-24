import Foundation

/// 分析の概観に並べる主要種目（Issue #84）。
enum KeyExercises {
    /// 概観のカードが画面を埋め尽くさない数。
    static let pinLimit = 4
    static let defaultCount = 3

    /// ピン留めをその順に先に出し、残りの枠を BIG3 優先・セット数の多い順で埋める。
    /// 1つピン留めしただけで他のカードが消えると、ピン留めが「絞り込み」に見えてしまう。
    /// trained はセット数の多い順に並んでいること。記録の無い種目は出さない。
    static func select(trained: [TrainedExercise], pinned: [UUID], primaryLifts: Set<UUID>) -> [UUID] {
        let recorded = Set(trained.map(\.exerciseID))
        let pinnedAndRecorded = pinned.filter(recorded.contains)
        let primary = trained.filter { primaryLifts.contains($0.exerciseID) }
        let others = trained.filter { !primaryLifts.contains($0.exerciseID) }
        let fill = (primary + others).map(\.exerciseID).filter { !pinnedAndRecorded.contains($0) }
        return pinnedAndRecorded + fill.prefix(max(defaultCount - pinnedAndRecorded.count, 0))
    }

    /// 上限を超えたら一番古いピンを外す。選び直しを強いるより、新しく押した方を優先する。
    static func togglingPin(_ id: UUID, in pinned: [UUID]) -> [UUID] {
        if pinned.contains(id) { return pinned.filter { $0 != id } }
        return Array((pinned + [id]).suffix(pinLimit))
    }
}

/// 1種目の、期間内の伸び（Issue #84）。
struct ExerciseTrend: Equatable, Sendable {
    let exerciseID: UUID
    let exerciseName: String
    let metric: ProgressMetric
    /// 期間内の値。古い順。
    let values: [Double]
    /// 期間に関係なく一番新しい値。期間内に記録が無くても、過去の記録があれば出す。
    let latest: Double?
    /// 期間内の最初の記録との差。期間内に2回以上無ければ nil。
    let change: Double?

    static func make(exerciseID: UUID, exerciseName: String, points: [ExerciseProgressPoint], from start: Date?) -> ExerciseTrend {
        let metric = ProgressMetric.available(for: points)[0]
        let values = points
            .filter { point in start.map { point.date >= $0 } ?? true }
            .compactMap(metric.value(of:))
        let change = values.count >= 2 ? values.last.flatMap { last in values.first.map { last - $0 } } : nil
        return ExerciseTrend(
            exerciseID: exerciseID,
            exerciseName: exerciseName,
            metric: metric,
            values: values,
            latest: points.compactMap(metric.value(of:)).last,
            change: change
        )
    }

    /// ひとことまとめに出す伸び。回数や補助の重さとは比べられないので、挙げた重量で見る種目だけから選ぶ。
    /// 表示は小数1桁まで丸めるので、それより小さい伸びは「伸びた」と見せられない。
    static let minimumVisibleGain = 0.05

    static func biggestGain(in trends: [ExerciseTrend]) -> ExerciseTrend? {
        trends
            .filter { ![.maxReps, .leastAssistance].contains($0.metric) && ($0.change ?? 0) >= minimumVisibleGain }
            .max { ($0.change ?? 0) < ($1.change ?? 0) }
    }
}

/// 自己ベストがどれだけ更新されていないか（Issue #81）。
enum ExerciseStagnation {
    /// 最後に自己ベストを更新した日から何週経ったか。初回は比べる記録が無く更新扱いにならないので、
    /// 更新がまだ無ければ初めて行った日から数える。行ったことが無ければ nil。
    static func weeksSinceBest(
        of exerciseID: UUID,
        workouts: [Workout],
        events: [PersonalRecordEvent],
        now: Date,
        calendar: Calendar
    ) -> Int? {
        let firstPerformed = workouts
            .filter { $0.status == .completed && $0.exercises.contains { $0.exerciseID == exerciseID && !$0.workingSets.isEmpty } }
            .map(\.startedAt)
            .min()
        guard let since = PersonalRecords.lastRecordDate(of: exerciseID, in: events) ?? firstPerformed else { return nil }
        let days = calendar.dateComponents([.day], from: calendar.startOfDay(for: since), to: calendar.startOfDay(for: now)).day ?? 0
        return max(0, days) / 7
    }
}

/// 種目ページの自己ベスト（Issue #84, #81）。指標ごとに、初めてその値に届いた記録を持つ。
struct ExerciseBests: Equatable, Sendable {
    struct Best: Equatable, Sendable {
        let value: Double
        let date: Date
        let workoutID: UUID
        let set: LoggedSetValue?
    }

    let topWeight: Best?
    let estimatedOneRepMax: Best?
    let mostReps: Best?
    let leastAssistance: Best?

    static let empty = make(points: [])

    static func make(points: [ExerciseProgressPoint]) -> ExerciseBests {
        let leastAssistance = best(.leastAssistance, in: points)
        return ExerciseBests(
            topWeight: best(.maxWeight, in: points),
            estimatedOneRepMax: best(.estimatedOneRepMax, in: points),
            // 補助を増やせば回数は伸びるため、補助つき種目では回数だけを良い記録にしない（Issue #135）。
            mostReps: leastAssistance == nil ? best(.maxReps, in: points) : nil,
            leastAssistance: leastAssistance
        )
    }

    private static func best(_ metric: ProgressMetric, in points: [ExerciseProgressPoint]) -> Best? {
        var best: Best?
        for point in points.sorted(by: { $0.date < $1.date }) {
            guard let value = metric.value(of: point) else { continue }
            if let best, metric.lowerIsBetter ? value >= best.value : value <= best.value { continue }
            best = Best(value: value, date: point.date, workoutID: point.workoutID, set: metric.sourceSet(of: point))
        }
        return best
    }
}

/// 週の目標を何週達成したか（Issue #84）。
struct WeeklyGoalAchievement: Equatable, Sendable {
    let achieved: Int
    let total: Int

    /// 今週と、期間が週の途中から始まった最初の週は丸1週ないので、目標に届くまで分母に入れない。
    static func make(weeks: [TrainingWeeks.Week], goal: Int, periodStart: Date) -> WeeklyGoalAchievement {
        let counted = weeks.indices.filter { index in
            let isPartial = index == weeks.count - 1 || (index == 0 && weeks[0].start < periodStart)
            return !isPartial || weeks[index].count >= goal
        }
        return WeeklyGoalAchievement(achieved: counted.count { weeks[$0].count >= goal }, total: counted.count)
    }
}

/// 19部位の週平均セット数と、目安に対する段階（Issue #84）。ホームの筋肉マップと同じ部位・同じ目安。
struct MuscleBalanceRow: Equatable, Sendable {
    let muscle: Muscle
    let setsPerWeek: Double
    let level: MuscleVolumeLevel
}

enum MuscleBalance {
    /// 足りない部位から見えるよう、少ない順に並べる。同じなら全身図の並び順。
    static func rows(setsPerWeek: [Muscle: Double], target: Int) -> [MuscleBalanceRow] {
        let bodyOrder = Dictionary(uniqueKeysWithValues: Muscle.allCases.enumerated().map { ($1, $0) })
        let rows: [MuscleBalanceRow] = Muscle.allCases.map { muscle in
            let sets = setsPerWeek[muscle] ?? 0
            return MuscleBalanceRow(muscle: muscle, setsPerWeek: sets, level: MuscleVolumeLevel(setsPerWeek: sets, target: target))
        }
        return rows.sorted { lhs, rhs in
            lhs.setsPerWeek != rhs.setsPerWeek
                ? lhs.setsPerWeek < rhs.setsPerWeek
                : bodyOrder[lhs.muscle, default: 0] < bodyOrder[rhs.muscle, default: 0]
        }
    }

    static func onTargetCount(in rows: [MuscleBalanceRow]) -> Int {
        rows.count { $0.level == .enough }
    }
}

/// 1部位の週ごとのセット数の推移（Issue #81）。
enum MuscleTrend {
    struct Week: Equatable, Sendable {
        let start: Date
        let sets: Double
    }

    /// from を含む週から to を含む週まで。記録の無い週も 0 で並べる。
    static func weekly(
        _ muscle: Muscle,
        workouts: [Workout],
        weights: (UUID) -> [Muscle: Double],
        from start: Date,
        to end: Date,
        calendar: Calendar
    ) -> [Week] {
        let byWeek = Dictionary(grouping: workouts.filter { $0.status == .completed }) {
            TrainingWeeks.start(of: $0.startedAt, calendar: calendar)
        }
        return TrainingWeeks.counts(of: [], from: start, to: end, calendar: calendar).map { week in
            let sets = TrainingSummary.setsByMuscle(workouts: byWeek[week.start] ?? [], weights: weights)[muscle] ?? 0
            return Week(start: week.start, sets: sets)
        }
    }
}
