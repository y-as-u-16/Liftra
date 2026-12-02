import Foundation
import SwiftData

// 将来の CloudKit 同期（設計書 13.2）に備え、unique 制約を付けず全項目に既定値を置く。
// CloudKit は unique 制約と既定値の無い非 Optional 属性を受け付けない。
@Model
final class ExerciseModel {
    var id: UUID = UUID()
    var masterKey: String?
    var names: [String: String] = [:]
    var aliases: [String] = []
    var isCustom: Bool = false
    var isArchived: Bool = false
    var createdAt: Date = Date()
    var updatedAt: Date = Date()

    init(exercise: Exercise, now: Date) {
        id = exercise.id
        masterKey = exercise.masterKey
        names = exercise.names
        aliases = exercise.aliases
        isCustom = exercise.isCustom
        createdAt = now
        updatedAt = now
    }

    var domain: Exercise {
        Exercise(id: id, masterKey: masterKey, names: names, aliases: aliases, isCustom: isCustom)
    }
}
