import Foundation
import SwiftData

/// 終了してから続きを始めるまでの空き時間（Issue #124）。
/// WorkoutModel に項目を足すと、関連でつながる種目・セットのモデルまで旧版の凍結コピーが要るため、別のモデルにする。
@Model
final class WorkoutBreakModel {
    var id: UUID = UUID()
    var workoutID: UUID = UUID()
    var startedAt: Date = Date()
    var seconds: Double = 0

    init(workoutID: UUID, interval: DateInterval) {
        self.workoutID = workoutID
        startedAt = interval.start
        seconds = interval.duration
    }

    var interval: DateInterval {
        DateInterval(start: startedAt, duration: max(0, seconds))
    }
}
