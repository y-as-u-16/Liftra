import AppIntents

// フレーズには必ずアプリ名を含める決まりがある。また、フレーズに埋め込めるのは
// AppEntity / AppEnum の引数だけで、重量・回数（Double / Int）は Siri が後から聞き返す。
// 日本語のフレーズは AppShortcuts.xcstrings で与える。
struct LiftraShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: StartWorkoutIntent(),
            phrases: [
                "Start a workout in \(.applicationName)",
            ],
            shortTitle: "Start Workout",
            systemImageName: "play.circle"
        )
        AppShortcut(
            intent: FinishWorkoutIntent(),
            phrases: [
                "Finish my workout in \(.applicationName)",
            ],
            shortTitle: "Finish Workout",
            systemImageName: "flag.checkered"
        )
        AppShortcut(
            intent: LogSetIntent(),
            phrases: [
                "Log \(\.$exercise) in \(.applicationName)",
                "Record \(\.$exercise) in \(.applicationName)",
            ],
            shortTitle: "Log Set",
            systemImageName: "dumbbell"
        )
        AppShortcut(
            intent: LogCurrentExerciseSetIntent(),
            phrases: [
                "Log a set in \(.applicationName)",
            ],
            shortTitle: "Log Set for Current Exercise",
            systemImageName: "plus.circle"
        )
        AppShortcut(
            intent: RepeatLastSetIntent(),
            phrases: [
                "Repeat last set in \(.applicationName)",
                "Same again in \(.applicationName)",
            ],
            shortTitle: "Repeat Last Set",
            systemImageName: "arrow.clockwise"
        )
        AppShortcut(
            intent: UndoLastSetIntent(),
            phrases: [
                "Undo last set in \(.applicationName)",
            ],
            shortTitle: "Undo Last Set",
            systemImageName: "arrow.uturn.backward"
        )
        AppShortcut(
            intent: ExtendRestTimerIntent(),
            phrases: ["Extend my rest in \(.applicationName)"],
            shortTitle: "Extend Rest",
            systemImageName: "plus.circle"
        )
        AppShortcut(
            intent: SkipRestTimerIntent(),
            phrases: ["Skip my rest in \(.applicationName)"],
            shortTitle: "Skip Rest",
            systemImageName: "forward.end"
        )
        AppShortcut(
            intent: GetWorkoutStatusIntent(),
            phrases: ["How is my workout going in \(.applicationName)"],
            shortTitle: "Workout Status",
            systemImageName: "list.bullet.clipboard"
        )
        AppShortcut(
            intent: GetPreviousRecordIntent(),
            phrases: ["What did I do last time on \(\.$exercise) in \(.applicationName)"],
            shortTitle: "Previous Record",
            systemImageName: "clock.arrow.circlepath"
        )
    }
}
