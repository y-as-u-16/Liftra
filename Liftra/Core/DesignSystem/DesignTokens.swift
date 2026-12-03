import SwiftUI

/// デザイントークン（docs/ui-spec-phase4.md 2章）。色は Assets.xcassets（ライト・ダークの両方）で定義する。
/// 黒（AccentColor）＝終わったこと、朱（LiftraVoice）＝いまのこと。朱の面は1画面に1つまで。
/// 筋肉マップの量だけは、段階を見分けやすいよう赤（LiftraMuscle）の濃淡で表す。
enum Spacing {
    static let xs: CGFloat = 4
    static let s: CGFloat = 8
    static let m: CGFloat = 12
    static let l: CGFloat = 16
    static let xl: CGFloat = 24
    static let xxl: CGFloat = 32
}

enum Radius {
    static let card: CGFloat = 20
    static let control: CGFloat = 14
}

enum Layout {
    /// 設計書 11 章「タップ領域は原則 44pt 以上」。ジムで汗をかいた指でも押せる大きさ。
    static let minTapTarget: CGFloat = 44
    static let primaryButtonHeight: CGFloat = 56
}

extension Font {
    /// 重量・回数などの数値。桁がそろうよう等幅数字にする（設計書 11 章）。
    static func liftraNumber(_ style: Font.TextStyle, weight: Font.Weight = .semibold) -> Font {
        .system(style, design: .rounded, weight: weight).monospacedDigit()
    }
}
