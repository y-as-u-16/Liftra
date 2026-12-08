import SwiftUI

/// 作ったつもりが、同じ名前で削除・非表示にしていた種目を戻したことの知らせ（Issue #52, #73）。
/// 黙っていると、新しく作れなかったように見える。
struct RestoredExerciseNotice: Equatable {
    let name: String
    let isCustom: Bool

    init(name: String, isCustom: Bool) {
        self.name = name
        self.isCustom = isCustom
    }

    init?(_ added: AddedCustomExercise, name: String) {
        guard added.wasRestored else { return nil }
        self.init(name: name, isCustom: added.exercise.isCustom)
    }

    var title: LocalizedStringResource {
        "Showing \(name) again"
    }

    var message: LocalizedStringResource {
        isCustom
            ? "You had deleted an exercise with this name, so it's back instead of a new one. Its past workouts are kept, and any muscles you picked replace the old ones."
            : "This is a built-in exercise you had hidden, so it's back in your list. Its past workouts are kept."
    }
}

extension View {
    /// isSuspended の間は出さない。種目選びのシートの上では親のアラートを出せないため、閉じてから出す。
    func restoredExerciseAlert(_ notice: Binding<RestoredExerciseNotice?>, isSuspended: Bool = false) -> some View {
        alert(
            Text(notice.wrappedValue?.title ?? ""),
            isPresented: Binding(
                get: { notice.wrappedValue != nil && !isSuspended },
                set: { if !$0 { notice.wrappedValue = nil } }
            ),
            presenting: notice.wrappedValue
        ) { _ in
            Button("OK") {}
        } message: { shown in
            Text(shown.message)
        }
    }
}
