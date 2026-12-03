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

    @Test(arguments: [(0.0, 0.0), (2.5, 0.25), (10.0, 1.0), (25.0, 1.0), (-3.0, 0.0), (.nan, 0.0), (.infinity, 0.0)])
    func 目安に対する進み具合は0から1に収める(setsPerWeek: Double, expected: Double) {
        #expect(MuscleVolumeLevel.progress(setsPerWeek: setsPerWeek) == expected)
    }

    @Test(arguments: [(5.0, 6, MuscleVolumeLevel.moderate), (6.0, 6, .enough), (9.0, 20, .low), (10.0, 20, .moderate)])
    func 段階は利用者の選んだ目安で決まる(setsPerWeek: Double, target: Int, expected: MuscleVolumeLevel) {
        #expect(MuscleVolumeLevel(setsPerWeek: setsPerWeek, target: target) == expected)
    }

    @Test func 目安を下げると同じ量でも濃く塗られる() {
        #expect(MuscleVolumeLevel.progress(setsPerWeek: 3, target: 6) == 0.5)
        #expect(MuscleVolumeLevel.progress(setsPerWeek: 3, target: 12) == 0.25)
    }

    @Test func 目安に届いた部位の数を数える() {
        let loads: [MuscleGroup: Double] = [.chest: 8, .back: 6, .quadriceps: 5.9, .other: 30]

        #expect(MuscleVolume.onTargetCount(in: loads, target: 6) == 2)
        #expect(MuscleVolume.onTargetCount(in: loads, target: 10) == 0)
    }

    @Test func 週あたりは今日を含めた期間の日数を7で割った端数の週で均す() {
        let calendar = Calendar(identifier: .gregorian)
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let start = calendar.date(byAdding: .day, value: -27, to: now)!
        let oneDayAgo = calendar.date(byAdding: .day, value: -1, to: now)!

        let fourWeeks = MuscleVolume.setsPerWeek(setsByMuscleGroup: [.chest: 20], from: start, to: now, calendar: calendar)
        let shorterThanAWeek = MuscleVolume.setsPerWeek(setsByMuscleGroup: [.chest: 3], from: oneDayAgo, to: now, calendar: calendar)

        #expect(fourWeeks[.chest] == 5)
        #expect(shorterThanAWeek[.chest] == 3)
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
