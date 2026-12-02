import Foundation

/// 実施中トレーニングの保存に合わせた副作用（休憩の通知・Live Activity・画面への知らせ）。
/// actor にして1件ずつ処理し、同時の書き込みで Live Activity が二重に始まらないようにする。
actor ActiveWorkoutEffects {
    private let notifications = RestTimerNotifications()
    private let liveActivity = RestLiveActivityController()

    func sync(_ workout: Workout?) async {
        await notifications.sync(workout)
        await liveActivity.sync(workout)
        NotificationCenter.default.post(name: .liftraActiveWorkoutChanged, object: nil)
    }
}
