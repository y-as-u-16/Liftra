import Foundation
import UserNotifications

/// ローカル通知の予約・取り消し。テストで差し替えられるように protocol にしておく。
protocol NotificationScheduling: Sendable {
    func schedule(id: String, at date: Date, title: String, body: String) async
    func cancel(id: String) async
}

struct UserNotificationScheduler: NotificationScheduling {
    func schedule(id: String, at date: Date, title: String, body: String) async {
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = .default
        content.interruptionLevel = .timeSensitive
        let interval = max(1, date.timeIntervalSinceNow)
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: interval, repeats: false)
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: [id])
        // 予約に失敗しても記録そのものは成功しているため、通知が出ないだけにとどめる。
        try? await center.add(UNNotificationRequest(identifier: id, content: content, trigger: trigger))
    }

    func cancel(id: String) async {
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [id])
    }

    static func requestAuthorization() async {
        _ = try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])
    }
}

/// 実施中トレーニングの休憩に合わせて、終了通知を予約し直す。休憩が無ければ取り消す。
struct RestTimerNotifications: Sendable {
    static let notificationID = "liftra.rest-timer"

    private let scheduler: any NotificationScheduling
    private let now: @Sendable () -> Date

    init(scheduler: any NotificationScheduling = UserNotificationScheduler(), now: @escaping @Sendable () -> Date = Date.init) {
        self.scheduler = scheduler
        self.now = now
    }

    func sync(_ workout: Workout?) async {
        guard let workout, let rest = workout.rest, rest.isRunning(at: now()) else {
            await scheduler.cancel(id: Self.notificationID)
            return
        }
        await scheduler.schedule(
            id: Self.notificationID,
            at: rest.endsAt,
            title: String(localized: RestMessages.notificationTitle),
            body: String(localized: RestMessages.next(workout.nextSet))
        )
    }
}
