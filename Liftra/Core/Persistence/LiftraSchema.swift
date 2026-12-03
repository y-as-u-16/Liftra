import Foundation
import SwiftData

// モデルを変えるときは、このファイルの V1 を残したまま V2 を足し、MigrationPlan に段を追加する。
// 適用済みのスキーマを書き換えると、既存の利用者のストアが開けなくなる。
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

enum LiftraMigrationPlan: SchemaMigrationPlan {
    static var schemas: [any VersionedSchema.Type] { [LiftraSchemaV1.self, LiftraSchemaV2.self, LiftraSchemaV3.self] }
    // どの段もモデルを1つ足しただけなので軽量移行で足りる。
    static var stages: [MigrationStage] {
        [
            .lightweight(fromVersion: LiftraSchemaV1.self, toVersion: LiftraSchemaV2.self),
            .lightweight(fromVersion: LiftraSchemaV2.self, toVersion: LiftraSchemaV3.self),
        ]
    }
}

enum LiftraModelContainer {
    /// Phase 0 の `default.store` とは別名にする。未配布の PoC のデータは引き継がない（docs/DEVELOPMENT.md）。
    static let storeFileName = "Liftra.store"

    static func make(inMemory: Bool = false) throws -> ModelContainer {
        if inMemory {
            let schema = Schema(versionedSchema: LiftraSchemaV3.self)
            let configuration = ModelConfiguration(schema: schema, isStoredInMemoryOnly: true)
            return try ModelContainer(for: schema, migrationPlan: LiftraMigrationPlan.self, configurations: [configuration])
        }
        let directory = URL.applicationSupportDirectory
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        return try make(url: directory.appending(path: storeFileName))
    }

    /// 移行のテストで、古い版で作ったストアを開くためにも使う。
    static func make(url: URL) throws -> ModelContainer {
        let schema = Schema(versionedSchema: LiftraSchemaV3.self)
        let configuration = ModelConfiguration(schema: schema, url: url)
        return try ModelContainer(for: schema, migrationPlan: LiftraMigrationPlan.self, configurations: [configuration])
    }
}

/// ストアを開けなかったことを表す。画面と Siri はこれを受けて、記録できないことを伝える。
struct StoreUnavailableError: Error {
    let underlying: any Error
}
