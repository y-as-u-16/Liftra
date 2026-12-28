import SwiftUI

/// 購入と復元の結果のうち、画面の変化だけでは伝わらないものを知らせる文言。
struct AdFreeNotice: Equatable {
    let title: LocalizedStringResource
    let message: LocalizedStringResource
}

extension AdFreePurchaseOutcome {
    /// 成立したときは画面が登録中に変わり、やめたときは本人が分かっているので、何も出さない。
    var notice: AdFreeNotice? {
        switch self {
        case .purchased, .cancelled:
            nil
        case .pending:
            AdFreeNotice(title: "Waiting for Approval", message: "Ads will turn off once your purchase is approved.")
        case .notAllowed:
            AdFreeNotice(
                title: "Purchases Are Turned Off",
                message: "In-app purchases aren't allowed on this device. Check Screen Time restrictions in the Settings app."
            )
        case .failed:
            AdFreeNotice(
                title: "Couldn't Subscribe",
                message: "The purchase wasn't completed. Check your connection and try again."
            )
        }
    }
}

extension AdFreeRestoreOutcome {
    var notice: AdFreeNotice? {
        switch self {
        case .cancelled:
            nil
        case .restored:
            AdFreeNotice(title: "Purchase Restored", message: "Ads are off.")
        case .nothingToRestore:
            AdFreeNotice(title: "Nothing to Restore", message: "This Apple Account has no active Liftra subscription.")
        case .failed:
            AdFreeNotice(
                title: "Couldn't Restore",
                message: "Your purchases couldn't be checked. Check your connection and try again."
            )
        }
    }
}

extension View {
    func adFreeNotice(_ notice: Binding<AdFreeNotice?>) -> some View {
        alert(
            notice.wrappedValue.map { Text($0.title) } ?? Text(verbatim: ""),
            isPresented: Binding(
                get: { notice.wrappedValue != nil },
                set: { if !$0 { notice.wrappedValue = nil } }
            ),
            presenting: notice.wrappedValue
        ) { _ in
            Button("OK", role: .cancel) {}
        } message: {
            Text($0.message)
        }
    }
}
