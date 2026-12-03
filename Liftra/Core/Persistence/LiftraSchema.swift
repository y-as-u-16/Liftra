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

enum LiftraMigrationPlan: SchemaMigrationPlan {
    static var schemas: [any VersionedSchema.Type] { [LiftraSchemaV1.self, LiftraSchemaV2.self] }
    // モデルを1つ足しただけなので軽量移行で足りる。順番の枠が無い間はメニューの並び順で回る。
    static var stages: [MigrationStage] {
        [.lightweight(fromVersion: LiftraSchemaV1.self, toVersion: LiftraSchemaV2.self)]
    }
}

enum LiftraModelContainer {
    /// Phase 0 の `default.store` とは別名にする。未配布の PoC のデータは引き継がない（docs/DEVELOPMENT.md）。
    static let storeFileName = "Liftra.store"

    static func make(inMemory: Bool = false) throws -> ModelContainer {
        let schema = Schema(versionedSchema: LiftraSchemaV2.self)
        let configuration: ModelConfiguration
        if inMemory {
            configuration = ModelConfiguration(schema: schema, isStoredInMemoryOnly: true)
        } else {
            let directory = URL.applicationSupportDirectory
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            configuration = ModelConfiguration(schema: schema, url: directory.appending(path: storeFileName))
        }
        return try ModelContainer(for: schema, migrationPlan: LiftraMigrationPlan.self, configurations: [configuration])
    }
}

/// ストアを開けなかったことを表す。画面と Siri はこれを受けて、記録できないことを伝える。
struct StoreUnavailableError: Error {
    let underlying: any Error
}
