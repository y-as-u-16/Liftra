import Testing
import UIKit
@testable import Liftra

struct LaunchSplashTests {
    @Test func 普段は0点35秒見せてから0点3秒で消す() throws {
        let splash = try #require(LaunchSplash.make(reduceMotion: false, isAutomated: false))

        #expect(splash.holdSeconds == 0.35)
        #expect(splash.fadeSeconds == 0.3)
    }

    @Test func 視差効果を減らす設定ならフェードせずに切り替える() throws {
        let splash = try #require(LaunchSplash.make(reduceMotion: true, isAutomated: false))

        #expect(splash.holdSeconds == 0.35)
        #expect(splash.fadeSeconds == 0)
    }

    @Test func テストやデモデータの起動では出さない() {
        #expect(LaunchSplash.make(reduceMotion: false, isAutomated: true) == nil)
    }

    @Test func 起動マークは数値を変えずにDisplayP3として読み替える() throws {
        let original = UIImage(resource: .launchMark)
        let originalImage = try #require(original.cgImage)

        let image = try #require(original.readAsDisplayP3())
        let reinterpreted = try #require(image.cgImage)

        #expect(reinterpreted.colorSpace?.name == CGColorSpace.displayP3)
        #expect(reinterpreted.dataProvider?.data == originalImage.dataProvider?.data)
        #expect(image.scale == original.scale)
    }

    // 地を焼き込んだ PNG なので、LiftraBackground だけ変えると起動画面に四角が出る（#117）
    // ビルドには端末の倍率の PNG しか入らないため、@2x も見られるようリポジトリの PNG を直接読む
    @Test(arguments: [UIUserInterfaceStyle.light, .dark], [2, 3])
    func 起動マークの地はLiftraBackgroundと同じ色(style: UIUserInterfaceStyle, scale: Int) throws {
        let name = "LaunchMark\(style == .dark ? "-dark" : "")@\(scale)x.png"
        let url = URL(filePath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .appending(path: "Liftra/Resources/Assets.xcassets/LaunchMark.imageset/\(name)")
        let mark = try #require(UIImage(contentsOfFile: url.path())?.cgImage, "\(name) を読めない")
        let background = UIColor(resource: .liftraBackground).resolvedColor(with: UITraitCollection(userInterfaceStyle: style))

        let corner = try #require(srgbComponents(ofTopLeftPixelOf: mark))
        let expected = try #require(srgbComponents(of: background))

        for (actual, want) in zip(corner, expected) {
            #expect(abs(Int(actual) - Int(want)) <= 1, "\(name): \(corner) と \(expected)")
        }
    }

    private func srgbComponents(ofTopLeftPixelOf image: CGImage) -> [UInt8]? {
        guard let corner = image.cropping(to: CGRect(x: 0, y: 0, width: 1, height: 1)) else { return nil }
        return drawOnePixel { $0.draw(corner, in: CGRect(x: 0, y: 0, width: 1, height: 1)) }
    }

    private func srgbComponents(of color: UIColor) -> [UInt8]? {
        drawOnePixel { context in
            context.setFillColor(color.cgColor)
            context.fill(CGRect(x: 0, y: 0, width: 1, height: 1))
        }
    }

    private func drawOnePixel(_ draw: (CGContext) -> Void) -> [UInt8]? {
        guard let srgb = CGColorSpace(name: CGColorSpace.sRGB),
              let context = CGContext(
                  data: nil, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4, space: srgb,
                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
              ) else { return nil }
        draw(context)
        guard let data = context.data else { return nil }
        let pixel = data.bindMemory(to: UInt8.self, capacity: 4)
        return [pixel[0], pixel[1], pixel[2]]
    }
}
