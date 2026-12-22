# Third-party licenses

Liftra に同梱しているサードパーティの素材とライセンス。

## MuscleMap

- 出典: https://github.com/melihcolpan/MuscleMap
- 使っている部分: `Sources/MuscleMap/Data/MaleFrontPaths.swift`・`MaleBackPaths.swift` の SVG パス（`Liftra/Features/Home/Presentation/BodyMap/BodyMapPathData.swift` に変換して同梱）
- アプリ内では、筋肉マップの「図のライセンス」から全文を表示する

```
MIT License

Copyright (c) 2026 Melih Colpan

Permission is hereby granted, free of charge, to any person obtaining a copy
of this software and associated documentation files (the "Software"), to deal
in the Software without restriction, including without limitation the rights
to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the Software is
furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
SOFTWARE.
```

## react-native-body-highlighter

- 出典: https://github.com/HichamELBSI/react-native-body-highlighter
- 使っている部分: `assets/bodyFront.ts`・`assets/bodyBack.ts` の SVG パス。MuscleMap の男性の図はこのパスを引き継いでおり、上記の `BodyMapPathData.swift` にも含まれる
- アプリ内では、筋肉マップの「図のライセンス」から全文を表示する

```
MIT License

Copyright (c) 2022 ELABBASSI Hicham

Permission is hereby granted, free of charge, to any person obtaining a copy
of this software and associated documentation files (the "Software"), to deal
in the Software without restriction, including without limitation the rights
to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the Software is
furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
SOFTWARE.
```

## Google Mobile Ads SDK / Google User Messaging Platform SDK

- 出典: https://github.com/googleads/swift-package-manager-google-mobile-ads ・ https://github.com/googleads/swift-package-manager-google-user-messaging-platform
- 使っている部分: Swift Package Manager で取り込む広告表示と同意取得の SDK（コードは同梱せず、ビルド時に取得する）
- 配布用パッケージは Apache License 2.0（全文: https://www.apache.org/licenses/LICENSE-2.0 ）。SDK 本体のバイナリは Google の利用規約に従う（https://developers.google.com/admob/terms ）
