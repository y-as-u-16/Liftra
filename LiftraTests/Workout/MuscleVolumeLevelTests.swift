import Foundation
import Testing
@testable import Liftra

struct MuscleVolumeLevelTests {
    @Test(arguments: [
        (0.0, MuscleVolumeLevel.none),
        (0.3, .low),
        (4.9, .low),
        (5.0, .moderate),
        (9.9, .moderate),
        (10.0, .enough),
        (25.0, .enough),
    ])
    func 週のセット数を目安と比べて4段階にする(setsPerWeek: Double, expected: MuscleVolumeLevel) {
        #expect(MuscleVolumeLevel(setsPerWeek: setsPerWeek) == expected)
    }

    @Test func 全身図に出す部位は全身とその他を含まない() {
        #expect(MuscleGroup.trainable.count == 10)
        #expect(!MuscleGroup.trainable.contains(.fullBody))
        #expect(!MuscleGroup.trainable.contains(.other))
    }

    @Test func 足りない部位は少ない順に並べ一度もやっていない部位も含む() {
        let loads: [MuscleGroup: Double] = [.chest: 12, .back: 4, .quadriceps: 7, .other: 1]

        let lacking = MuscleVolumeLevel.lacking(in: loads)

        #expect(lacking.prefix(7).allSatisfy { loads[$0] == nil })
        #expect(Array(lacking.suffix(2)) == [.back, .quadriceps])
        #expect(!lacking.contains(.chest))
        #expect(!lacking.contains(.other))
        #expect(lacking.count == 9)
    }
}
