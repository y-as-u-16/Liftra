import Foundation

/// 図のデータ元のライセンス全文。MIT の条件により、図のデータと一緒にアプリへ同梱する。
/// MuscleMap の絵は react-native-body-highlighter のパスを引き継いでいるため、両方の表示が要る。
enum BodyMapLicense {
    static let source = "MuscleMap"
    static let url = URL(string: "https://github.com/melihcolpan/MuscleMap")
    // 段落内の改行は行末の \ でつなぎ、画面幅で折り返させる。
    static let text = """
        MuscleMap
        https://github.com/melihcolpan/MuscleMap

        MIT License

        Copyright (c) 2026 Melih Colpan

        \(permission)

        react-native-body-highlighter
        https://github.com/HichamELBSI/react-native-body-highlighter

        MIT License

        Copyright (c) 2022 ELABBASSI Hicham

        \(permission)
        """

    private static let permission = """
        Permission is hereby granted, free of charge, to any person obtaining a copy \
        of this software and associated documentation files (the "Software"), to deal \
        in the Software without restriction, including without limitation the rights \
        to use, copy, modify, merge, publish, distribute, sublicense, and/or sell \
        copies of the Software, and to permit persons to whom the Software is \
        furnished to do so, subject to the following conditions:

        The above copyright notice and this permission notice shall be included in all \
        copies or substantial portions of the Software.

        THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR \
        IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY, \
        FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE \
        AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER \
        LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, \
        OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE \
        SOFTWARE.
        """
}
