import CoreData
import Foundation
import SwiftData

/// 古い版のストアを、SwiftData のモデルクラスを通さずに Core Data で書く（移行のテスト用）。
/// 凍結コピーの `LiftraSchemaV1.ExerciseModel` と今の `ExerciseModel` は実体名が同じで、並行する別のテストが今の版を使っていると
/// SwiftData が取り違えて古いストアに新しい項目を書こうとし、テストのプロセスごと落ちる（CI で再現）。
enum LegacyStore {
    struct UnbuildableModel: Error {}

    static func insert(
        _ entityName: String,
        values: [String: Any],
        schema versionedSchema: any VersionedSchema.Type,
        at url: URL
    ) throws {
        guard #available(iOS 26, *),
              let model = NSManagedObjectModel.makeManagedObjectModel(for: Schema(versionedSchema: versionedSchema)) else {
            throw UnbuildableModel()
        }
        let coordinator = NSPersistentStoreCoordinator(managedObjectModel: model)
        let store = try coordinator.addPersistentStore(type: .sqlite, at: url)
        let context = NSManagedObjectContext(.privateQueue)
        context.persistentStoreCoordinator = coordinator
        try context.performAndWait {
            let object = NSEntityDescription.insertNewObject(forEntityName: entityName, into: context)
            for (key, value) in values {
                object.setValue(value, forKey: key)
            }
            try context.save()
        }
        try coordinator.remove(store)
    }
}
