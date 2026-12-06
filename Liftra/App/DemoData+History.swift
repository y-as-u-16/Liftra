#if DEBUG
import Foundation

/// `history` シナリオの約1年ぶん（8〜365日前）。乱数は使わず、日付から決まるので毎回同じデータになる。
///
/// - 365〜280日前：初心者期。ルーティンなしの全身トレーニングを週2回
/// - 279〜8日前：Push / Pull / Legs を A・B の2種類で回す。ときどき腕の日を挟む
/// - 重量は1年かけて伸び、200〜240日前は停滞する。12週前はディロード（8割の重量）
/// - 2週間の空白・週6回の週・4週間で1回だけの時期・調子の悪い日・中止したトレーニングも入れる
extension DemoData {
    struct SplitRoutines {
        let push: Routine
        let pull: Routine
        let legs: Routine
    }

    private static let beginnerDays = 280...365
    private static let vacationWeeks = 4...5
    private static let busyWeek = 9
    private static let deloadWeek = 12
    private static let sparseWeeks = 22...25
    private static let sparseMonthSessionDay = 165
    private static let plateauDays = 200...240
    private static let sessionHours = [7, 19, 12, 20, 6, 18]
    static let cancelledDaysAgo = [47, 190]

    static func yearOfHistory(
        routines: SplitRoutines,
        exercise: @escaping (String) -> Exercise,
        now: Date,
        languageCode: String,
        calendar: Calendar = .current
    ) throws -> [Workout] {
        let words = DemoWords(isJapanese: languageCode.hasPrefix("ja"))
        let today = calendar.startOfDay(for: now)
        var workouts: [Workout] = []
        var sessionIndex = 0
        var splitIndex = 0
        var lastArmDaySplitIndex: Int?

        for daysAgo in stride(from: 365, through: 8, by: -1) where trains(daysAgo: daysAgo) {
            defer { sessionIndex += 1 }
            let day = DemoDay(daysAgo: daysAgo, sessionIndex: sessionIndex)
            let templates = DemoTemplates(exercise: exercise, day: day)
            let session: DemoSession
            if beginnerDays.contains(daysAgo) {
                session = DemoSession(name: words.fullBody, routineID: nil, plan: templates.fullBody())
            } else if splitIndex % 9 == 8, lastArmDaySplitIndex != splitIndex {
                // 腕の日は割り込みにして splitIndex を進めない。進めると Push / Pull / Legs の1回が抜ける。
                lastArmDaySplitIndex = splitIndex
                session = DemoSession(name: words.armDay, routineID: nil, plan: templates.armDay())
            } else {
                let variantB = (splitIndex / 3) % 2 == 1
                let (routine, plan) = switch splitIndex % 3 {
                case 0: (routines.push, templates.push(variantB: variantB))
                case 1: (routines.pull, templates.pull(variantB: variantB))
                default: (routines.legs, templates.legs(variantB: variantB))
                }
                splitIndex += 1
                session = DemoSession(name: routine.name, routineID: routine.id, plan: plan)
            }

            var workout = try finishedWorkout(
                name: session.name,
                routineID: session.routineID,
                startedAt: startTime(daysAgo: daysAgo, sessionIndex: sessionIndex, today: today, calendar: calendar),
                languageCode: languageCode,
                plan: session.plan
            )
            workout.note = words.note(for: day)
            if sessionIndex % 9 == 4, !workout.exercises.isEmpty {
                workout.exercises[0].note = words.formNote
            }
            workouts.append(workout)
        }

        // 中止したトレーニング。履歴や週の回数に出ないことを確かめる用。同じ日に完了したトレーニングもある日を選んでいる。
        for daysAgo in cancelledDaysAgo {
            let started = startTime(daysAgo: daysAgo, sessionIndex: daysAgo, today: today, calendar: calendar)
            workouts.append(try Workout.start(name: routines.push.name, at: started, routineID: routines.push.id)
                .finished(at: started.addingTimeInterval(4 * 60)))
        }
        return workouts
    }

    private static func trains(daysAgo: Int) -> Bool {
        let week = daysAgo / 7
        let weekday = daysAgo % 7
        if beginnerDays.contains(daysAgo) { return weekday == 1 || weekday == 4 }
        if vacationWeeks.contains(week) { return false }
        if sparseWeeks.contains(week) { return daysAgo == sparseMonthSessionDay }
        if week == busyWeek { return weekday != 3 }
        if week % 4 == 2 { return [0, 1, 3, 4, 6].contains(weekday) }
        return [1, 3, 5].contains(weekday)
    }

    private static func startTime(daysAgo: Int, sessionIndex: Int, today: Date, calendar: Calendar) -> Date {
        let day = calendar.date(byAdding: .day, value: -daysAgo, to: today) ?? today
        let hour = sessionHours[sessionIndex % sessionHours.count]
        let minute = (sessionIndex * 17) % 60
        return calendar.date(bySettingHour: hour, minute: minute, second: 0, of: day) ?? day
    }

    fileprivate static func progress(daysAgo: Int) -> Double {
        // 停滞期のぶん後ろへずらし、8日前でちょうど 1 になるようにする。
        let shifted = daysAgo < plateauDays.lowerBound
            ? daysAgo + plateauDays.count - 1
            : min(max(daysAgo, plateauDays.upperBound), 365)
        let span = Double(365 - (8 + plateauDays.count - 1))
        return min(1, max(0, Double(365 - shifted) / span))
    }

    fileprivate static func isDeload(daysAgo: Int) -> Bool {
        daysAgo / 7 == deloadWeek
    }
}

private struct DemoSession {
    let name: String
    let routineID: UUID?
    let plan: DemoData.Plan
}

/// その日の重量の伸び具合と調子。
private struct DemoDay {
    let daysAgo: Int
    let sessionIndex: Int

    var progress: Double { DemoData.progress(daysAgo: daysAgo) }
    var isDeload: Bool { DemoData.isDeload(daysAgo: daysAgo) }
    var isOffDay: Bool { sessionIndex % 13 == 7 }

    func kg(_ start: Double, _ end: Double, step: Double = 2.5) -> Double {
        let raw = (start + (end - start) * progress) * (isDeload ? 0.8 : 1)
        return max(0, (raw / step).rounded() * step)
    }

    func reps(_ reps: [Int]) -> [Int] {
        isOffDay ? reps.map { max(1, $0 - 2) } : reps
    }
}

private struct DemoTemplates {
    let exercise: (String) -> Exercise
    let day: DemoDay

    enum Finisher {
        case dropSet
        case failure
    }

    func fullBody() -> DemoData.Plan {
        let variantB = day.sessionIndex % 2 == 1
        return [
            (exercise(variantB ? "leg_press" : "barbell_squat"), sets(variantB ? day.kg(80, 160, step: 5) : day.kg(50, 100), [10, 10, 10], warmup: !variantB)),
            (exercise("barbell_bench_press"), sets(day.kg(40, 75), [10, 10, 8])),
            (exercise(variantB ? "assisted_pull_up" : "lat_pulldown"), sets(variantB ? day.kg(40, 0, step: 5) : day.kg(35, 60), [10, 8, 8])),
            (exercise(variantB ? "side_raise" : "leg_curl"), sets(variantB ? day.kg(6, 12, step: 1) : day.kg(25, 50), [12, 12, 10])),
            (exercise("crunch"), sets(0, [20, 18, 15])),
        ]
    }

    func push(variantB: Bool) -> DemoData.Plan {
        if variantB {
            return [
                (exercise("dumbbell_shoulder_press"), sets(day.kg(12, 24, step: 2), [10, 9, 8], warmup: true)),
                (exercise("decline_bench_press"), sets(day.kg(40, 80), [8, 8, 7])),
                (exercise("dips"), sets(day.kg(0, 15), [10, 9, 8])),
                (exercise("cable_crossover"), sets(day.kg(10, 20), [12, 12, 12], finisher: finisher(.dropSet))),
                (exercise("skull_crusher"), sets(day.kg(15, 30), [10, 10, 8])),
                (exercise("overhead_triceps_extension"), sets(day.kg(10, 20, step: 2), [12, 10, 10])),
            ]
        }
        return [
            (exercise("barbell_bench_press"), sets(day.kg(45, 75), [8, 8, 8, 6], warmup: true)),
            (exercise("incline_dumbbell_press"), sets(day.kg(14, 26, step: 2), [10, 9, 8])),
            (exercise("overhead_press"), sets(day.kg(25, 40), [8, 8, 7])),
            (exercise("side_raise"), sets(day.kg(6, 12, step: 1), [15, 12, 12], finisher: finisher(.dropSet))),
            (exercise("triceps_pushdown"), sets(day.kg(15, 30), [12, 10, 10])),
        ]
    }

    func pull(variantB: Bool) -> DemoData.Plan {
        if variantB {
            return [
                (exercise("pull_up"), sets(day.kg(0, 10), [8, 7, 6])),
                (exercise("one_arm_dumbbell_row"), sets(day.kg(16, 32, step: 2), [10, 10, 9])),
                (exercise("seated_cable_row"), sets(day.kg(35, 65), [12, 10, 10])),
                (exercise("rear_delt_fly"), sets(day.kg(4, 10, step: 1), [15, 15, 12])),
                (exercise("barbell_shrug"), sets(day.kg(50, 100, step: 5), [12, 12, 10])),
                (exercise("hammer_curl"), sets(day.kg(8, 16, step: 1), [10, 10, 8], finisher: finisher(.failure))),
            ]
        }
        return [
            (exercise("barbell_deadlift"), sets(day.kg(60, 120, step: 5), [5, 5, 5], warmup: true)),
            (exercise("lat_pulldown"), sets(day.kg(35, 60), [10, 10, 9])),
            (exercise("bent_over_row"), sets(day.kg(35, 60), [8, 8, 8])),
            (exercise("face_pull"), sets(day.kg(10, 20), [15, 15, 12])),
            (exercise("barbell_curl"), sets(day.kg(20, 35), [10, 9, 8], finisher: finisher(.failure))),
        ]
    }

    func legs(variantB: Bool) -> DemoData.Plan {
        if variantB {
            return [
                (exercise("front_squat"), sets(day.kg(40, 80), [6, 6, 6], warmup: true)),
                (exercise("romanian_deadlift"), sets(day.kg(50, 100, step: 5), [10, 8, 8])),
                (exercise("bulgarian_split_squat"), sets(day.kg(8, 20, step: 2), [10, 10, 8])),
                (exercise("hip_thrust"), sets(day.kg(40, 120, step: 5), [12, 10, 10])),
                (exercise("seated_calf_raise"), sets(day.kg(20, 50, step: 5), [15, 15, 12])),
                (exercise("ab_roller"), sets(0, [10, 10, 8])),
            ]
        }
        return [
            (exercise("barbell_squat"), sets(day.kg(55, 100), [5, 5, 5, 5], warmup: true)),
            (exercise("leg_press"), sets(day.kg(90, 160, step: 5), [10, 10, 9])),
            (exercise("leg_extension"), sets(day.kg(25, 55), [12, 12, 10], finisher: finisher(.dropSet))),
            (exercise("leg_curl"), sets(day.kg(25, 50), [12, 10, 10])),
            (exercise("standing_calf_raise"), sets(day.kg(40, 90, step: 5), [15, 15, 12])),
            (exercise("hanging_leg_raise"), sets(0, [12, 10, 9])),
        ]
    }

    func armDay() -> DemoData.Plan {
        [
            (exercise("close_grip_bench_press"), sets(day.kg(35, 65), [8, 8, 7], warmup: true)),
            (exercise("preacher_curl"), sets(day.kg(15, 30), [10, 10, 8])),
            (exercise("triceps_pushdown"), sets(day.kg(15, 30), [12, 12, 10], finisher: finisher(.dropSet))),
            (exercise("dumbbell_curl"), sets(day.kg(8, 12, step: 1), [12, 10, 10], finisher: finisher(.failure))),
            (exercise("wrist_curl"), sets(day.kg(6, 14, step: 1), [15, 15, 12])),
        ]
    }

    /// 4回に1回だけ仕上げのセットを入れる。毎回だとセット種別の表示が見分けにくい。
    private func finisher(_ finisher: Finisher) -> Finisher? {
        day.sessionIndex % 4 == 0 ? finisher : nil
    }

    private func sets(_ kg: Double, _ reps: [Int], warmup: Bool = false, finisher: Finisher? = nil) -> [DemoData.DemoSet] {
        var result = day.reps(reps).map { DemoData.DemoSet(weightKg: kg, reps: $0) }
        if warmup, kg > 0 {
            result.insert(DemoData.DemoSet(weightKg: (kg / 2 / 2.5).rounded() * 2.5, reps: 10, setType: .warmup), at: 0)
        }
        switch finisher {
        case .dropSet:
            let last = result.last?.reps ?? 10
            result.append(DemoData.DemoSet(weightKg: (kg * 0.7).rounded(), reps: last + 4, setType: .dropSet))
        case .failure:
            if let last = result.indices.last { result[last].setType = .failure }
        case nil:
            break
        }
        return result
    }
}

/// デモ用の文言。アプリの翻訳ファイルに混ぜないよう、ここで言語ごとに持つ。
private struct DemoWords {
    let isJapanese: Bool

    var fullBody: String { isJapanese ? "全身" : "Full Body" }
    var armDay: String { isJapanese ? "腕の日" : "Arm Day" }
    var formNote: String { isJapanese ? "フォームを動画で確認。肘が開きぎみ" : "Filmed my form. Elbows flaring a bit" }

    func note(for day: DemoDay) -> String? {
        if day.isDeload { return isJapanese ? "ディロード週。重量は8割" : "Deload week. 80% of usual weight" }
        if day.isOffDay { return isJapanese ? "寝不足で回数が落ちた" : "Short on sleep, reps dropped" }
        if day.sessionIndex % 11 == 3 { return isJapanese ? "調子よし。次回は重量を上げる" : "Felt strong. Go heavier next time" }
        return nil
    }
}
#endif
