import Foundation

/// 分割法とメニューを、そのまま人やアプリに渡せる文章にする（Issue #130）。
/// LINE やメモに貼っても読めるよう、Markdown の記号は使わない。
struct RoutineTextFormatter {
    let exercises: [Exercise]
    /// 休憩タイマーを使わない人は種目の既定の休憩に従っていないので、false なら自分で決めた休憩だけを書く。
    let includesDefaultRest: Bool
    let locale: Locale

    static func make(exercises: [Exercise], languageCode: String, dependencies: AppDependencies) async -> RoutineTextFormatter {
        RoutineTextFormatter(
            exercises: exercises,
            includesDefaultRest: await dependencies.getRestTimerEnabled.execute(),
            locale: Locale(identifier: languageCode)
        )
    }

    func text(for split: Split) -> String {
        let rotated = Set(split.rotation.map(\.id))
        let menus = split.routines.map { routine in
            menu(routine, isOutsideRotation: split.isRotationEnabled && !rotated.contains(routine.id))
        }
        return ([localized("My workout split:"), rotation(of: split)] + menus).joined(separator: "\n\n")
    }

    func text(for routine: Routine) -> String {
        [localized("My workout menu:"), menu(routine, isOutsideRotation: false)].joined(separator: "\n\n")
    }

    private func rotation(of split: Split) -> String {
        guard split.isRotationEnabled else { return localized("I don't rotate my menus in a fixed order.") }
        let days = split.rotation.count
        let title = if let next = split.nextIndex {
            localized("Rotation (\(days)-day cycle, next: day \(next + 1))")
        } else {
            localized("Rotation (\(days)-day cycle)")
        }
        return ([title] + numbered(split.rotation.map(\.name))).joined(separator: "\n")
    }

    private func menu(_ routine: Routine, isOutsideRotation: Bool) -> String {
        let name = routine.name.trimmingCharacters(in: .whitespacesAndNewlines)
        let title = localized("[\(name.isEmpty ? localized("New Menu") : name)]")
        let muscles = routine.targetMuscles.map { localized($0.displayName) }.joined(separator: " · ")
        var lines = [title + (muscles.isEmpty ? "" : " \(muscles)")]
        if isOutsideRotation {
            lines.append(localized("(Not in the rotation)"))
        }
        lines += routine.exercises.isEmpty ? [localized("No exercises in this menu.")] : numbered(routine.exercises.map(line))
        return lines.joined(separator: "\n")
    }

    private func line(_ planned: RoutineExercise) -> String {
        let exercise = exercises.first { $0.id == planned.exerciseID }
        let name = exercise?.displayName(languageCode: locale.language.languageCode?.identifier) ?? localized("Unknown exercise")
        var plan = localized("\(planned.setCount) sets")
        if let reps = planned.targetReps {
            plan += " × " + localized("\(reps) reps")
        }
        if let weight = planned.targetWeightKg, weight > 0 {
            plan += " (\(weight.formatted(.number.precision(.fractionLength(0...2)).grouping(.never).locale(locale))) kg)"
        }
        guard let rest = restSeconds(of: planned, exercise: exercise) else { return localized("\(name): \(plan)") }
        return localized("\(name): \(plan), rest \(PlannedExerciseFormat.rest(rest))")
    }

    private func restSeconds(of planned: RoutineExercise, exercise: Exercise?) -> Int? {
        if let seconds = planned.restSeconds { return seconds }
        return includesDefaultRest ? exercise?.defaultRestSeconds ?? Workout.defaultRestSeconds : nil
    }

    private func numbered(_ items: [String]) -> [String] {
        items.enumerated().map { "\($0.offset + 1). \($0.element)" }
    }

    private func localized(_ resource: LocalizedStringResource) -> String {
        var resource = resource
        resource.locale = locale
        return String(localized: resource)
    }
}
