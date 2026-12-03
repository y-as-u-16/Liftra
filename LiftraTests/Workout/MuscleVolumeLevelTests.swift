import Foundation
import Testing
@testable import Liftra

struct MuscleVolumeLevelTests {
    @Test(arguments: [
        (0.0, MuscleVolumeLevel.untrained),
        (0.04, .untrained),
        (0.3, .low),
        (4.94, .low),
        (4.96, .moderate),
        (5.0, .moderate),
        (9.94, .moderate),
        (9.96, .enough),
        (10.0, .enough),
        (25.0, .enough),
        (-1.0, .untrained),
        (.nan, .untrained),
        (.infinity, .untrained),
    ])
    func 週のセット数を表示と同じ小数1桁で目安と比べて4段階にする(setsPerWeek: Double, expected: MuscleVolumeLevel) {
        #expect(MuscleVolumeLevel(setsPerWeek: setsPerWeek) == expected)
    }

    @Test func 全身図に出す部位は全身とその他を除いたすべて() {
        #expect(Set(MuscleGroup.trainable) == Set(MuscleGroup.allCases).subtracting([.fullBody, .other]))
    }

    @Test func 足りない部位は少ない順に並べ一度もやっていない部位も含む() {
        let loads: [MuscleGroup: Double] = [.chest: 12, .back: 4, .quadriceps: 7, .other: 1]
        let untrained = MuscleGroup.trainable.filter { loads[$0] == nil }

        let lacking = MuscleVolumeLevel.lacking(in: loads)

        #expect(Set(lacking.prefix(untrained.count)) == Set(untrained))
        #expect(Array(lacking.suffix(2)) == [.back, .quadriceps])
        #expect(lacking.count == untrained.count + 2)
        #expect(!lacking.contains(.chest))
        #expect(!lacking.contains(.other))
    }
}
