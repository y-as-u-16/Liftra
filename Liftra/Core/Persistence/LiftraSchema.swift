import Foundation
import SwiftData

// モデルを変えるときは、前の版を残したまま版を足し、MigrationPlan に段を追加する。
// 適用済みのスキーマを書き換えると、既存の利用者のストアが開けなくなる。
// 項目を変えたモデルは、前の版の形を凍結コピーとして版の中に残す（変えていないモデルは共有している）。版はモデルの形で見分けるため、
// 今のモデルを古い版にも使うと、古いストアがどの版にも当たらず開けなくなる。
enum LiftraSchemaV1: VersionedSchema {
    static var versionIdentifier: Schema.Version { Schema.Version(1, 0, 0) }

    static var models: [any PersistentModel.Type] {
        [
            ExerciseModel.self,
            WorkoutModel.self,
            WorkoutExerciseModel.self,
            WorkoutSetModel.self,
            RoutineModel.self,
            RoutineExerciseModel.self,
        ]
    }

    /// V1〜V3 の種目。V4 で効き具合（Issue #75）と部位の編集済み（Issue #74）の項目を足す前の形。
    @Model
    final class ExerciseModel {
        var id: UUID = UUID()
        var masterKey: String?
        var names: [String: String] = [:]
        var aliases: [String] = []
        var muscleGroupRaw: String = MuscleGroup.other.rawValue
        var secondaryMusclesRaw: [String] = []
        var equipmentRaw: String = Equipment.other.rawValue
        var trackingTypeRaw: String = TrackingType.weightAndReps.rawValue
        var defaultRestSeconds: Int?
        var isCustom: Bool = false
        var isArchived: Bool = false
        var createdAt: Date = Date()
        var updatedAt: Date = Date()

        init() {}
    }
}

/// 分割法を回す順番（SplitSlotModel）を足した版（Issue #27）。既存のモデルは変えていない。
enum LiftraSchemaV2: VersionedSchema {
    static var versionIdentifier: Schema.Version { Schema.Version(2, 0, 0) }

    static var models: [any PersistentModel.Type] {
        LiftraSchemaV1.models + [SplitSlotModel.self]
    }
}

/// 種目ごとのメモ（ExerciseNoteModel）を足した版（Issue #46）。既存のモデルは変えていない。
enum LiftraSchemaV3: VersionedSchema {
    static var versionIdentifier: Schema.Version { Schema.Version(3, 0, 0) }

    static var models: [any PersistentModel.Type] {
        LiftraSchemaV2.models + [ExerciseNoteModel.self]
    }
}

/// 種目に効き具合（Issue #75）と部位の編集済みの印（Issue #74）を足した版。
enum LiftraSchemaV4: VersionedSchema {
    static var versionIdentifier: Schema.Version { Schema.Version(4, 0, 0) }

    static var models: [any PersistentModel.Type] {
        [
            ExerciseModel.self,
            WorkoutModel.self,
            WorkoutExerciseModel.self,
            WorkoutSetModel.self,
            RoutineModel.self,
            RoutineExerciseModel.self,
            SplitSlotModel.self,
            ExerciseNoteModel.self,
        ]
    }
}

/// 続きから記録したトレーニングの空き時間（WorkoutBreakModel）を足した版（Issue #124）。既存のモデルは変えていない。
enum LiftraSchemaV5: VersionedSchema {
    static var versionIdentifier: Schema.Version { Schema.Version(5, 0, 0) }

    static var models: [any PersistentModel.Type] {
        LiftraSchemaV4.models + [WorkoutBreakModel.self]
    }
}

enum LiftraMigrationPlan: SchemaMigrationPlan {
    static var schemas: [any VersionedSchema.Type] {
        [LiftraSchemaV1.self, LiftraSchemaV2.self, LiftraSchemaV3.self, LiftraSchemaV4.self, LiftraSchemaV5.self]
    }

    static var stages: [MigrationStage] {
        [
            .lightweight(fromVersion: LiftraSchemaV1.self, toVersion: LiftraSchemaV2.self),
            .lightweight(fromVersion: LiftraSchemaV2.self, toVersion: LiftraSchemaV3.self),
            fillMuscleTargets,
            .lightweight(fromVersion: LiftraSchemaV4.self, toVersion: LiftraSchemaV5.self),
        ]
    }

    /// 既存の種目の効き具合を、主働筋は「多め」・補助筋は「少なめ」として書き込む（Issue #75）。
    /// save しないと移行が終わった扱いにならず、起動のたびにやり直しになる。
    private static var fillMuscleTargets: MigrationStage {
        .custom(
            fromVersion: LiftraSchemaV3.self,
            toVersion: LiftraSchemaV4.self,
            willMigrate: nil,
            didMigrate: { context in
                for model in try context.fetch(FetchDescriptor<ExerciseModel>()) where model.muscleTargetsRaw.isEmpty {
                    model.muscleTargetsRaw = model.domain.muscleTargets.map(MuscleTargetCoding.encode)
                }
                try context.save()
            }
        )
    }
}

enum LiftraModelContainer {
    /// Phase 0 の `default.store` とは別名にする。未配布の PoC のデータは引き継がない（docs/DEVELOPMENT.md）。
    static let storeFileName = "Liftra.store"
    private typealias CurrentSchema = LiftraSchemaV5

    static func make(inMemory: Bool = false) throws -> ModelContainer {
        if inMemory {
            let schema = Schema(versionedSchema: CurrentSchema.self)
            let configuration = ModelConfiguration(schema: schema, isStoredInMemoryOnly: true)
            return try ModelContainer(for: schema, migrationPlan: LiftraMigrationPlan.self, configurations: [configuration])
        }
        let directory = URL.applicationSupportDirectory
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        return try make(url: directory.appending(path: storeFileName))
    }

    /// 移行のテストで、古い版で作ったストアを開くためにも使う。
    static func make(url: URL) throws -> ModelContainer {
        let schema = Schema(versionedSchema: CurrentSchema.self)
        let configuration = ModelConfiguration(schema: schema, url: url)
        return try ModelContainer(for: schema, migrationPlan: LiftraMigrationPlan.self, configurations: [configuration])
    }
}

/// ストアを開けなかったことを表す。画面と Siri はこれを受けて、記録できないことを伝える。
struct StoreUnavailableError: Error {
    let underlying: any Error
}
