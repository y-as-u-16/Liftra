// LaunchMark*.svg を起動画面用の @2x/@3x PNG に書き出す。
// qlmanage は地を白で塗り色も sRGB からずれるため、NSImage で sRGB として描く。
// 起動画面は画像の色プロファイルを無視し、数値を Display P3 として出す（iOS 18 以降。sRGB の画像だと鮮やかすぎる）。
// そこで P3 に換算した数値を sRGB の札のまま保存する。札を P3 にしても actool が sRGB に戻してしまう。
// アプリ内で同じ画像を描くときは LaunchSplashView が同じ読み替えをして揃える。
// 起動画面は透過部分を白で塗るため、LiftraBackground と同じ色を地に敷く。
//
// Usage: swift design/export-launch-mark.swift   （リポジトリ直下から）

import AppKit

let svgSide: CGFloat = 1024
// 起動画面の画像は拡大縮小されない。1 単位を 0.25pt とし、この枠を 218x116pt で切り出す
let cropBox = CGRect(x: 76, y: 280, width: 872, height: 464)
let pointsPerUnit: CGFloat = 0.25
let outputDirectory = "Liftra/Resources/Assets.xcassets/LaunchMark.imageset"

func export(svg: String, suffix: String, background: NSColor) throws {
    guard let image = NSImage(contentsOfFile: "design/\(svg).svg") else {
        throw NSError(domain: "export", code: 1, userInfo: [NSLocalizedDescriptionKey: "\(svg).svg を読めない"])
    }
    for scale in [2, 3] {
        let pixelsPerUnit = pointsPerUnit * CGFloat(scale)
        let width = Int(cropBox.width * pixelsPerUnit)
        let height = Int(cropBox.height * pixelsPerUnit)
        guard let rep = NSBitmapImageRep(
            bitmapDataPlanes: nil, pixelsWide: width, pixelsHigh: height,
            bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
            colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0
        )?.retagging(with: .sRGB) else {
            throw NSError(domain: "export", code: 2)
        }
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
        NSGraphicsContext.current?.imageInterpolation = .high
        background.setFill()
        CGRect(x: 0, y: 0, width: width, height: height).fill()
        // AppKit は左下原点なので、SVG の y を反転して枠の位置を合わせる
        let side = svgSide * pixelsPerUnit
        let origin = CGPoint(
            x: -cropBox.minX * pixelsPerUnit,
            y: -(svgSide - cropBox.maxY) * pixelsPerUnit
        )
        image.draw(in: CGRect(origin: origin, size: CGSize(width: side, height: side)))
        NSGraphicsContext.restoreGraphicsState()

        guard let p3Values = rep.converting(to: .displayP3, renderingIntent: .default)?.retagging(with: .sRGB),
              let png = p3Values.representation(using: .png, properties: [:]) else {
            throw NSError(domain: "export", code: 3)
        }
        let path = "\(outputDirectory)/LaunchMark\(suffix)@\(scale)x.png"
        try png.write(to: URL(fileURLWithPath: path))
        print("✓ \(path) \(width)x\(height)")
    }
}

func srgb(_ hex: Int) -> NSColor {
    NSColor(
        srgbRed: CGFloat((hex >> 16) & 0xFF) / 255,
        green: CGFloat((hex >> 8) & 0xFF) / 255,
        blue: CGFloat(hex & 0xFF) / 255,
        alpha: 1
    )
}

// LiftraBackground.colorset のライト・ダーク値
try export(svg: "LaunchMark", suffix: "", background: srgb(0xFAF8F4))
try export(svg: "LaunchMark-dark", suffix: "-dark", background: srgb(0x17181C))
