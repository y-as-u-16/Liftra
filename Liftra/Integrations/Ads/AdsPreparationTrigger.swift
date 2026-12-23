/// 広告の準備を始めるきっかけ。値が変わるたびに、始めてよいかを見直す。
struct AdsPreparationTrigger: Equatable {
    let isActive: Bool
    let hasFinishedWorkout: Bool
    let isRecording: Bool

    /// 何のアプリか分かる前に追跡の確認を出すと断られやすいため、最初のトレーニングを終えるまで待つ。
    var isReady: Bool { isActive && hasFinishedWorkout && !isRecording }
}
