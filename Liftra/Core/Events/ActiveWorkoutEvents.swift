import Foundation

extension Notification.Name {
    /// 実施中トレーニングが保存された。Siri やロック画面からの変更を、開いている画面に伝える。
    static let liftraActiveWorkoutChanged = Notification.Name("liftra.activeWorkoutChanged")
}
