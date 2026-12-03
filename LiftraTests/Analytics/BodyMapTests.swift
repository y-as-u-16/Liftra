import SwiftUI
import Testing
@testable import Liftra

struct SVGPathParserTests {
    @Test func 絶対座標の直線と閉じる命令を読む() throws {
        let path = try SVGPathParser.path(from: "M10 20L30 20 30 40z")

        #expect(path.boundingRect == CGRect(x: 10, y: 20, width: 20, height: 20))
    }

    @Test func 相対座標はひとつ前の点から進む() throws {
        let path = try SVGPathParser.path(from: "m10 10l5 0v5h-5z")

        #expect(path.boundingRect == CGRect(x: 10, y: 10, width: 5, height: 5))
    }

    @Test func 区切りを省いた数とフラグを読み分ける() throws {
        // `.5.5` は 0.5 と 0.5、`011` は large-arc=0・sweep=1・x=1。
        let compact = try SVGPathParser.path(from: "M0 0l.5.5a1 1 0 011 1z")
        let spaced = try SVGPathParser.path(from: "M0 0 l0.5 0.5 a1 1 0 0 1 1 1 z")

        #expect(compact.boundingRect == spaced.boundingRect)
    }

    @Test func 半円の円弧は半径ぶん膨らむ() throws {
        let path = try SVGPathParser.path(from: "M0 0a10 10 0 010 20")

        #expect(abs(path.boundingRect.maxX - 10) < 0.01)
        #expect(abs(path.boundingRect.height - 20) < 0.01)
    }

    @Test(arguments: ["L10 10", "M0 0X5", "M0 0L5"])
    func 読めない書き方はエラーにする(d: String) {
        #expect(throws: SVGPathParser.Failure.self) {
            try SVGPathParser.path(from: d)
        }
    }
}

struct BodyMapFigureTests {
    @Test func 同梱の筋肉図データはすべて読める() {
        for item in BodyMapPathData.front + BodyMapPathData.back {
            #expect(throws: Never.self, "\(item.slug)") {
                try SVGPathParser.path(from: item.d)
            }
        }
    }

    @Test func どの部位も全身図の前面か背面のどこかに載る() {
        let drawn = BodySide.allCases.flatMap { BodyMapFigure.of($0).layers.map(\.group) }

        #expect(Set(drawn) == Set(MuscleGroup.trainable))
    }

    @Test func VoiceOverでは各部位を前面と背面のどちらか一度だけ読む() {
        let readable = BodySide.allCases.map(BodyMapFigure.firstAppearingGroups(on:))

        #expect(readable.reduce(0) { $0 + $1.count } == MuscleGroup.trainable.count)
        #expect(readable.reduce(Set()) { $0.union($1) } == Set(MuscleGroup.trainable))
    }

    @Test func 輪郭のパーツを先に描き筋肉を上に重ねる() {
        for side in BodySide.allCases {
            let groups = BodyMapFigure.of(side).parts.map(\.group)
            let firstMuscle = groups.firstIndex { $0 != nil } ?? groups.endIndex

            #expect(groups[firstMuscle...].allSatisfy { $0 != nil })
        }
    }

    @Test func 表示枠に縦横比を保って中央に収める() {
        let figure = BodyMapFigure.front
        let frame = CGRect(x: 0, y: 0, width: 200, height: 1000)

        let fitted = figure.bounds.applying(figure.transform(fitting: frame))

        #expect(abs(fitted.midX - frame.midX) < 0.01)
        #expect(abs(fitted.midY - frame.midY) < 0.01)
        #expect(fitted.width <= frame.width + 0.01)
        #expect(fitted.height <= frame.height + 0.01)
        #expect(abs(fitted.width / fitted.height - figure.bounds.width / figure.bounds.height) < 0.001)
    }
}
