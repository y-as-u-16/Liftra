import Foundation

enum WorkoutShareText {
    static func date(_ date: Date) -> String {
        date.formatted(.dateTime.year().month(.abbreviated).day().weekday(.abbreviated))
    }

    static func topSet(_ entry: WorkoutShare.Entry) -> String {
        guard let reps = entry.topSet.reps else { return "—" }
        guard let weight = entry.topSet.weightKg, weight > 0 else {
            return entry.weightMeaning == .lifted ? String(localized: "\(reps) reps") : String(localized: "Bodyweight × \(reps)")
        }
        let text = "\(WorkoutFormat.weight(weight)) kg × \(reps)"
        return switch entry.weightMeaning {
        case .lifted: text
        case .addedToBodyweight: "+\(text)"
        case .assistance: String(localized: "Assist \(text)")
        }
    }

    static func unlisted(_ entries: [WorkoutShare.Entry]) -> String {
        String(localized: "+\(entries.count) more exercises · \(entries.reduce(0) { $0 + $1.setCount }) sets")
    }

    /// 画像の中身を VoiceOver で確かめるための説明。画像に出ない種目は、画像と同じく件数だけにする。
    static func accessibilityDescription(_ share: WorkoutShare) -> String {
        var parts = [date(share.date), share.name]
        if share.totalVolumeKg > 0 {
            let volume = WorkoutFormat.volume(share.totalVolumeKg)
            parts.append("\(String(localized: "Total Volume")) \(volume.value) \(volume.unit)")
        } else {
            parts.append("\(String(localized: "Exercise Count")) \(share.entries.count)")
        }
        parts.append(String(localized: "\(share.setCount) sets"))
        parts.append(WorkoutFormat.durationText(share.duration))
        parts += share.listedEntries.map { entry in
            let text = "\(entry.name) \(topSet(entry))"
            return entry.isPersonalRecord ? "\(text) \(String(localized: "PR"))" : text
        }
        if !share.unlistedEntries.isEmpty { parts.append(unlisted(share.unlistedEntries)) }
        let groups = share.muscles.map(\.muscle.group).reduce(into: [MuscleGroup]()) { groups, group in
            if !groups.contains(group) { groups.append(group) }
        }
        if !groups.isEmpty {
            let names = groups.map { String(localized: $0.displayName) }.formatted(.list(type: .and))
            parts.append(String(localized: "Muscles worked: \(names)"))
        }
        return parts.joined(separator: ", ")
    }
}
