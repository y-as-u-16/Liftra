import SwiftData

extension ModelContext {
    // Repository の context は actor が持ち続けるため、失敗した変更を残すと
    // 次に成功した保存へ紛れ込む（取り消したはずのセットが後から書き込まれる）。
    func saveOrRollback() throws {
        do {
            try save()
        } catch {
            rollback()
            throw error
        }
    }
}
