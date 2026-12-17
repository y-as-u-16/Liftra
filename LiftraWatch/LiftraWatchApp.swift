import SwiftUI

@main
struct LiftraWatchApp: App {
    @State private var store = SessionStore()
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            NavigationStack {
                SessionView(
                    session: store.session,
                    pendingCount: store.pendingCount,
                    isBusy: store.isBusy,
                    perform: store.perform
                )
            }
            .alert(
                "Not Saved on iPhone",
                isPresented: Binding(get: { store.failure != nil }, set: { if !$0 { store.dismissFailure() } })
            ) {
                Button("OK") { store.dismissFailure() }
            } message: {
                Text(verbatim: store.failure ?? "")
            }
            .task { store.start() }
            // 手首を上げて戻ってきたときに、iPhone で進んだ分を取り直す。
            .onChange(of: scenePhase) { _, phase in
                if phase == .active { Task { await store.sync() } }
            }
        }
    }
}
