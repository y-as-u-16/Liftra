# App icon / アプリアイコン

The icon is authored as SVG and rendered with macOS built-in tools only —
no ImageMagick, no Inkscape, nothing to install.

アイコンは SVG で作り、macOS 標準ツールだけで PNG 化する。
追加インストールは不要。

## Concept / 意図

バーベルを握るシャフトが、途中から声の波に変わる。「声で記録する筋トレアプリ」を
「バーベル ＋ 声」の2要素を並べずに、1本の線の置き換えで表す。

**波は中心から右側に寄せ、左右対称にしないこと。** 声で筋トレを記録する既存アプリには
「暗い地に明るい色、左右対称の縦棒波形」というアイコンが複数ある。対称な波形はそこへ寄る。

ほかに次の点も意図して選んでいる。変えるときは理由を確かめること。

| 決めたこと | 理由 |
|---|---|
| 生成り白の地 `#FAF8F4` | 競合の多くは暗い地。白地は棚で目立つ |
| 黒 `#17181C` と朱 `#FF4F1F` の2色だけ | 「重さ＝黒、声＝朱」と役割を分ける |
| プレートは片側1枚 | 2枚にすると縦棒が4本並び、対称な波形に見える |
| 波は山1・谷1の滑らかな曲線 | 尖らせたり山を増やしたりすると、心電図や「M」の字に見える |

複数案を 120px で比較して選んだ。検討中の候補は `design/candidates/` に置くが、
gitignore 済みでリポジトリには入らない。

`render.sh` は検討用に 512px と 120px を書き出す。**判断は必ず 120px で行う**
（ホーム画面の実寸。1024px では何でも良く見える）。生成物は gitignore 済み。

```bash
cd design
./render.sh              # design/*.svg を全部
./render.sh AppIcon.svg  # 個別
```

## Regenerating / 再生成

```bash
cd design

# Render at 2x, then downscale: smoother antialiasing than rendering at 1024.
# 2倍でレンダリングしてから縮小する。1024 で直接描くよりエッジが滑らかになる。
qlmanage -t -s 2048 -o . AppIcon.svg

sips -Z 1024 AppIcon.svg.png --out _big.png

# qlmanage always emits an alpha channel, which App Store Connect rejects.
# Round-tripping through JPEG is the only way to drop it with sips alone.
# qlmanage の出力は必ずアルファ付きになり、App Store Connect に弾かれる。
# sips だけでアルファを落とすには JPEG を経由するしかない。
sips -s format jpeg -s formatOptions best _big.png --out _flat.jpg
sips -s format png _flat.jpg --out ../Liftra/Resources/Assets.xcassets/AppIcon.appiconset/AppIcon1024.png

rm -f AppIcon.svg.png _big.png _flat.jpg

# Verify: must be 1024x1024 with hasAlpha: no
# 検証: 1024x1024 かつ hasAlpha: no であること
sips -g pixelWidth -g pixelHeight -g hasAlpha \
  ../Liftra/Resources/Assets.xcassets/AppIcon.appiconset/AppIcon1024.png
```

## Launch screen mark / 起動画面のマーク

`LaunchMark.svg`（ライト）と `LaunchMark-dark.svg`（ダーク）は、AppIcon.svg から地を除いたもの。
ダークの地にプレートの黒が沈むため、ダーク版はプレートを `#FAF8F4` にしている。
**マークの形を変えるときは3つの SVG をそろえる。**
**`LiftraBackground` の色を変えたら、PNG を書き出し直す。** 地を焼き込んでいるため、古いままだと起動画面にマークの四角が出る（#117。`LaunchSplashTests` で検出する）。

```bash
swift design/export-launch-mark.swift   # リポジトリ直下から
```

| 決めたこと | 理由 |
|---|---|
| 218x116pt の PNG（@2x/@3x） | 起動画面の画像は拡大縮小されず点サイズのまま出る |
| 地に `LiftraBackground` と同じ色を塗る（色はスクリプトが colorset から読む） | 起動画面は透過部分を白で塗るため、透過 PNG だと白い四角が出る |
| シミュレーターで確かめるときは新しい端末を作る | 起動画面のキャッシュはアプリを消して入れ直しても残り、古い画像のまま出ることがある |
| qlmanage ではなく Swift（NSImage）で書き出す | qlmanage は地を白で塗り、色も sRGB からずれる |

起動画面は Info.plist の `UILaunchScreen`（`UIImageName` / `UIColorName`）で設定している。
`INFOPLIST_KEY_UILaunchScreen_UIImageName` のようなビルド設定は Info.plist に反映されない。

## Constraints / 制約

| Rule | Why |
|---|---|
| No alpha channel | App Store Connect rejects icons with transparency / 透過があるとアップロードが弾かれる |
| No rounded corners | iOS applies the squircle mask itself; baking one in leaves a hairline at the edge / OS が角丸マスクを適用するため、自分でつけると縁に線が残る |
| Fill the full square | Same reason as above / 同上 |
| One 1024x1024 file only | `actool` generates 120x120, 152x152 and the rest at build time / 残りのサイズはビルド時に自動生成される |
| Keep the subject (plates and wave) inside the middle 80% | The corners are cropped by the mask; the bar-end caps sit at mid-height, so they may extend past it / 角はマスクで削られる。縦中央にあるバー端のキャップははみ出してよい |
| No `<text>` | It breaks if the rendering host lacks the font / フォントが無い環境で壊れる |

## The 120x120 error / 120x120 エラーについて

An upload failing with:

```
Missing required icon file. The bundle does not contain an app icon for
iPhone / iPod Touch of exactly '120x120' pixels
```

(error 90022, often together with 90713 `Missing Info.plist value ... CFBundleIconName`)
does **not** mean a 120x120 file is missing. It means the asset catalog has no image
at all — `Contents.json` carried the slots but no `filename` key. Adding the
single 1024 entry fixes every size at once.

このエラーは 120x120 のファイルが必要という意味ではない。アセットカタログに
画像が1枚も無い（`Contents.json` に `filename` が無い）状態を指す。
1024 を1件登録すれば全サイズが解決する。Liftra の初回 CD（#17）はこれで弾かれた。
