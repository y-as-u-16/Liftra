import Foundation

/// 実施中トレーニングの保存に合わせた副作用（休憩の通知・Live Activity・Watch・画面への知らせ）。
/// actor にして1件ずつ処理し、同時の書き込みで Live Activity が二重に始まらないようにする。
actor ActiveWorkoutEffects {
    private let notifications = RestTimerNotifications()
    private let liveActivity = RestLiveActivityController()
    private let watch: WatchConnectivityBridge

    init(watch: WatchConnectivityBridge) {
        self.watch = watch
    }

    func sync(_ workout: Workout?) async {
        await notifications.sync(workout)
        await liveActivity.sync(workout)
        await watch.publish(workout)
        NotificationCenter.default.post(name: .liftraActiveWorkoutChanged, object: nil)
    }
}
