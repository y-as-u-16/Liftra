import SwiftUI

@main
struct LiftraWatchApp: App {
    @State private var store = SessionStore()
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            NavigationStack {
                SessionView(snapshot: store.snapshot)
            }
            .task { store.start() }
            // 手首を上げて戻ってきたときに、iPhone で進んだ分を取り直す。
            .onChange(of: scenePhase) { _, phase in
                if phase == .active { store.refresh() }
            }
        }
    }
}
