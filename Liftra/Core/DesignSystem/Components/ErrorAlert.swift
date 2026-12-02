import SwiftUI

extension View {
    /// 文言が入ったら表示し、閉じたら nil に戻すアラート。閉じるボタンは必ず付ける（alert は自動で付けない）。
    func errorAlert(_ message: Binding<LocalizedStringResource?>) -> some View {
        alert(
            "Something went wrong",
            isPresented: Binding(
                get: { message.wrappedValue != nil },
                set: { if !$0 { message.wrappedValue = nil } }
            )
        ) {
            Button("OK", role: .cancel) {}
        } message: {
            if let text = message.wrappedValue {
                Text(text)
            }
        }
    }
}
