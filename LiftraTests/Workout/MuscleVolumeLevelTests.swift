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

    @Test(arguments: [(5.0, 6, MuscleVolumeLevel.moderate), (6.0, 6, .enough), (9.0, 20, .low), (10.0, 20, .moderate)])
    func 段階は利用者の選んだ目安で決まる(setsPerWeek: Double, target: Int, expected: MuscleVolumeLevel) {
        #expect(MuscleVolumeLevel(setsPerWeek: setsPerWeek, target: target) == expected)
    }

    /// 9.5セットと10セットがほぼ同じ濃さに塗られ、達成していないのに達成に見えた（Issue #79）。
    @Test(arguments: [(0.3, false), (4.9, false), (5.0, false), (9.5, false), (9.94, false), (9.96, true), (10.0, true), (25.0, true)])
    func 一番濃い色は目安に届いた部位だけに使う(setsPerWeek: Double, isOnTarget: Bool) {
        let opacity = MuscleVolumeLevel(setsPerWeek: setsPerWeek, target: 10).fillOpacity

        #expect((opacity == 1) == isOnTarget)
    }

    @Test func 塗りは段階ごとに濃くなる() {
        let opacities = MuscleVolumeLevel.allCases.map(\.fillOpacity)

        #expect(opacities == opacities.sorted())
        #expect(Set(opacities).count == MuscleVolumeLevel.allCases.count)
    }

    @Test func 目安に届いた部位の数を数える() {
        let loads: [Muscle: Double] = [.midChest: 8, .lats: 6, .quadriceps: 5.9]

        #expect(MuscleVolume.onTargetCount(in: loads, target: 6) == 2)
        #expect(MuscleVolume.onTargetCount(in: loads, target: 10) == 0)
    }

    @Test func 週あたりは今日を含めた期間の日数を7で割った端数の週で均す() {
        let calendar = Calendar(identifier: .gregorian)
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let start = calendar.date(byAdding: .day, value: -27, to: now)!
        let oneDayAgo = calendar.date(byAdding: .day, value: -1, to: now)!

        let fourWeeks = MuscleVolume.setsPerWeek(sets: [Muscle.midChest: 20], from: start, to: now, calendar: calendar)
        let shorterThanAWeek = MuscleVolume.setsPerWeek(sets: [Muscle.midChest: 3], from: oneDayAgo, to: now, calendar: calendar)

        #expect(fourWeeks[.midChest] == 5)
        #expect(shorterThanAWeek[.midChest] == 3)
    }

    @Test(arguments: [(MuscleMapPeriod.oneWeek, 7), (.oneMonth, 30), (.threeMonths, 91), (.oneYear, 365)])
    func 期間の始まりは今日から数えて直近にさかのぼる(period: MuscleMapPeriod, days: Int) throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(identifier: "Asia/Tokyo"))
        // 2026-12-03 12:00 JST
        let now = Date(timeIntervalSince1970: 1_796_266_800)

        let start = period.startDate(now: now, calendar: calendar)

        #expect(calendar.dateComponents([.day], from: start, to: calendar.startOfDay(for: now)).day == days)
    }
}
