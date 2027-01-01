# App Store 掲載画像の作り方

Cookory・BaseMatch と同じ方式。UI テストで撮り、キャプションを合成し、専用スクリプトで上げる。

## 1. 撮って合成する

```bash
# 6.9インチの端末を作る（初回だけ）。ほかの作業と取り合わないよう撮影専用にする
xcrun simctl create "Liftra Screenshots" \
  com.apple.CoreSimulator.SimDeviceType.iPhone-17-Pro-Max \
  com.apple.CoreSimulator.SimRuntime.iOS-27-0

scripts/capture-screenshots.sh <UDID>
```

`fastlane/screenshots/{ja,en-US}/` に 1320×2868（6.9インチ必須サイズ）・アルファ無しの PNG が6枚ずつできる。
App Store Connect はアルファ付き PNG を拒否するため、合成時に落としている。

| ファイル | 画面 | デモデータ |
|---|---|---|
| `01-musclemap` | ホームの筋肉マップ（目安を週6セット・1か月表示にして撮る） | `history` |
| `02-split` | メニュー（分割法） | `history` |
| `03-workout` | 記録画面と休憩タイマー | `activeWorkout` |
| `04-history` | 履歴とカレンダー | `history` |
| `05-analytics` | 分析 | `history` |
| `06-siri` | ショートカット App の Liftra（Siri から呼べる操作） | — |

1枚目は目を引く筋肉マップ。2枚目以降は App Store の説明文（`fastlane/metadata/ja/description.txt`）の見出しの順に合わせている。
キャプションは `tools/appstore/compose-screenshots.swift` にある。

デモデータは `-LiftraDemoScenario` でアプリが自前で投入する（`App/DemoData.swift`）。
メモリ上のストアに入れるので、端末の実データの有無に左右されない。

## 2. App Store Connect へ上げる

GitHub Actions から送る（#165）。Mac も 1Password も要らない。

1. 撮った画像をコミットし、PR で `main` に入れる。**`main` にある画像だけが送られる**
2. Actions タブ → Store → Run workflow で「確認だけ」を動かす。版の状態と、登録済みの内容との違いが出る。何も変えない
3. 同じ画面で「画像」を選んで動かす。終わると、枚数と並び順が手元と同じかまで確かめる

```bash
gh workflow run store.yml --ref main -f target=確認だけ
gh workflow run store.yml --ref main -f target=画像
```

編集できるバージョンの ja / en-US にある 6.9インチのスクショを、`fastlane/screenshots/` の内容と置き換える。

- **審査待ち・審査中・公開済みの版には送れない。** 何も変えずに失敗する。公開後は、先に「バージョンを作る」を動かす（`docs/DEVELOPMENT.md`）
- 画像の欠け・大きさ違い・透明の情報は、今ある画像を消す前に調べて止まる
- **途中で失敗したら、もう一度「画像」を動かす。** 全部消してから入れ直すので、二重にはならない。直すまでは画像が欠けたままなので、放置しない
- Apple Watch の画像（`fastlane/screenshots/watch/`）は送らない。App Store Connect の画面から手で入れる
- 手元から送るときは `op run --env-file=.env.fastlane -- bundle exec fastlane upload_screenshots`

**fastlane の `deliver` でスクショを送らないこと。** fastlane 2.238.0 の `overwrite_screenshots` は、
ASC 側の反映が間に合わず「アップロードされていない」と誤判定してリトライし、毎回二重に登録した。
2.239.0 で対策が入ったが（fastlane の PR 30150）、試していないので今の形を続ける。`tools/appstore/sync_screenshots.rb`（中身は `store_listing.rb`）は
削除 → 0 枚になるまで待機 → アップロード → 検証 を順に行うため、この問題が起きない。

## 素材の置き場所

| 対象 | 場所 | git |
|---|---|---|
| 掲載テキスト | `fastlane/metadata/` | 追跡する |
| iPhone のスクリーンショット | `fastlane/screenshots/{ja,en-US}/` | 追跡する（Actions から送るため。1回の作り直しで約10MB増えるので、送ると決めた画像だけコミットする） |
| Apple Watch のスクリーンショット | `fastlane/screenshots/watch/` | 除外 |
| 審査担当者向け連絡先 | `fastlane/metadata/review_information/` | **除外（個人情報）** |
| 撮影テスト | `LiftraUITests/`（`LiftraScreenshots` スキームでだけ動く。`Liftra` スキームの Cmd+U では走らない） | 追跡する |

## 撮影時の落とし穴

### Maestro では撮れない

iOS 27 のシミュレーターでは、Maestro のドライバーが動くとアプリが裏に回り、タップが届かなかった。
UI テスト（XCUITest）なら他の App（ショートカット）も同じテストで操作できる。

### ショートカット App に Liftra が出ない

App Shortcuts はアプリを一度起動すると登録される。テストは先に Liftra を起動してから
ショートカット App を開いているが、端末を作り直した直後は登録が遅れることがある。失敗したら再実行する。

### シミュレーターが不安定

`Application failed preflight checks` や `server died` は端末側の問題で、コードの誤りではない。
`xcrun simctl erase <UDID>` してから再実行する。
