import SwiftUI
import Testing
@testable import Liftra

struct SVGPathParserTests {
    @Test func 絶対座標の直線と閉じる命令を読む() throws {
        let path = try SVGPathParser.path(from: "M10 20L30 20 30 40z")

        #expect(path.boundingRect == CGRect(x: 10, y: 20, width: 20, height: 20))
    }

    @Test func 相対座標はひとつ前の点から進み座標が続けば同じ命令を繰り返す() throws {
        let path = try SVGPathParser.path(from: "m10 10l5 0 0 5h-5z")

        #expect(path.boundingRect == CGRect(x: 10, y: 10, width: 5, height: 5))
    }

    @Test func 閉じた後の相対座標は図形の始点から進む() throws {
        let path = try SVGPathParser.path(from: "M10 10h10v10zm5 5")

        #expect(path.currentPoint == CGPoint(x: 15, y: 15))
    }

    @Test func 区切りを省いた数とフラグと指数を通常の書き方と同じに読む() throws {
        // `.5.5` は 0.5 と 0.5、`011` は large-arc=0・sweep=1・x=1、`1e1` は 10。
        let compact = try SVGPathParser.path(from: "M0 0l.5.5a1 1 0 011 1c1e1 0-.5.5 2 2q3-3 4 4z")
        let spaced = try SVGPathParser.path(from: "M 0 0 l 0.5 0.5 a 1 1 0 0 1 1 1 c 10 0 -0.5 0.5 2 2 q 3 -3 4 4 z")

        #expect(compact.description == spaced.description)
    }

    @Test(arguments: [
        // (d, 外接矩形の右端, 下端)。始点 (0,0)・終点 (0,20)・半径 10 の半円は、向きで左右どちらかに膨らむ。
        ("M0 0A10 10 0 0 1 0 20", 10.0, 20.0),
        ("M0 0A10 10 0 0 0 0 20", 0.0, 20.0),
        // 半径が足りないときは、端点を通る大きさまで広げる。
        ("M0 0A1 1 0 0 1 0 20", 10.0, 20.0),
        // 大きい方の弧は、円の大部分を回る。
        ("M0 0A20 20 0 1 1 0 20", 37.3, 20.0),
    ])
    func 円弧は向きと大きさのフラグどおりに膨らむ(d: String, maxX: Double, maxY: Double) throws {
        // 制御点を含まない、線そのものの外接矩形で比べる。
        let box = try SVGPathParser.path(from: d).cgPath.boundingBoxOfPath

        #expect(abs(box.maxX - maxX) < 0.1)
        #expect(box.maxY >= maxY - 0.01)
    }

    @Test(arguments: ["L10 10", "M0 0X5", "M0 0L5", "M0 0 1e999 5", "M0 0a1 1 0 2 1 1 1"])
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

    @Test func 元データの部位名をアプリの部位に割り当て対応の無いものだけ輪郭にする() {
        let slugs = Set((BodyMapPathData.front + BodyMapPathData.back).map(\.slug))
        let outlines = slugs.filter { BodyMapFigure.group(forSlug: $0) == nil }

        #expect(outlines == ["neck", "adductors", "knees", "tibialis", "forearm", "hands", "ankles", "feet", "head", "hair"])
        #expect(BodyMapFigure.group(forSlug: "deltoids") == .shoulders)
        #expect(BodyMapFigure.group(forSlug: "upper-back") == .back)
        #expect(BodyMapFigure.group(forSlug: "obliques") == .core)
    }

    @Test func どの部位も全身図の前面か背面のどこかに載る() {
        let drawn = BodySide.allCases.flatMap { BodyMapFigure.of($0).layers.map(\.group) }

        #expect(Set(drawn) == Set(MuscleGroup.trainable))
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
