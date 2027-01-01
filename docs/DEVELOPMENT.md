# Development

## 必要なもの

- Xcode 27 以降（iOS 27 SDK。2027 年 4 月から App Store Connect の提出に必須。CI と CD も Xcode 27 を使う）
- 実機確認には iPhone（Siri を有効にしたもの）

## ビルドとテスト

```bash
# 依存方向と機密情報の検査、App Store 用スクリプトのテスト（CI の Guards と同じ）
./scripts/check-architecture.sh && ./scripts/check-no-secrets.sh
ruby tools/appstore/test/store_listing_test.rb
ruby tools/appstore/test/store_submission_test.rb

# ユニットテスト（CI と違い、iOS 27 なら StoreKit のテストも動く。「偽の決済で試す」を参照）
xcodebuild test -project Liftra.xcodeproj -scheme Liftra \
  -destination 'platform=iOS Simulator,name=iPhone 18 Pro' -only-testing:LiftraTests
```

## 開発の流れ

`~/dev/work-knowledge/playbooks/ios-app/07-workflow.md` と同じ。

1. Issue を立てる（背景・やること・完了条件）
2. `<type>/<Issue番号>-<slug>` のブランチを切る
3. 実装 → 検査 → テストを緑にする
4. PR 本文に `Closes #N` を書く（複数なら `Closes #1, closes #2`）
5. `gh pr checks <番号> --watch` で緑を確認してから `gh pr merge <番号> --merge --delete-branch --admin`

**マージしても TestFlight には上がらない（#155）。** 配信は頼まれたときだけ手動で行う（下の「CD」）。

**CI（ビルドとテスト）は PR でだけ走り、マージ後の `main` では走らない（#48）。** 代わりにルールセットでブランチを最新の `main` に追いつかせる条件を課している。`main` が先に進んだ PR は、GitHub の「Update branch」か `git merge origin/main` で更新し、CI をもう一度緑にしてからマージする。

**文書だけの PR では、ビルドとテストを飛ばす（#157）。** 対象は直下の `*.md`・`docs/`・`LICENSE` だけ。飛ばした `Build & Test` は合格として扱われる。`paths-ignore` は使わない（必須チェックが付かず、マージできなくなる）。

## CD（TestFlight 配信）

手動で動かしたときだけ、`.github/workflows/cd.yml` が `fastlane beta` を実行し、`main` の中身を TestFlight へ上げる。結果は GitHub の Actions タブで見る。アップロード後、TestFlight に出るまで数分かかる。

```bash
gh workflow run cd.yml --ref main
```

- Actions タブ → CD → Run workflow でも動かせる。`main` 以外を選ぶと、ジョブは飛ばされて配信されない
- **配信するまで気づけない壊れ方がある。** 次のものは CD でしか確かめておらず、CI が緑でも配信で失敗することがある
  - Release 構成でのビルド（CI は Debug のシミュレータ向け）
  - 本体・ウィジェット・Watch アプリの署名と、App Store Connect の受け付け
  - 本番の AdMob ID の検査（`scripts/write-release-config.sh`）
  - `fastlane/`・`Gemfile`・`.ruby-version`・`cd.yml` の変更（CI では実行しない）

用語:

- **lane**: fastlane の作業単位。`beta`（配信）・`next_build_number`（番号の確認）・`setup_certificates`（証明書の作成）がある
- **match**: 署名用の証明書とプロファイルを private リポジトリで共有する仕組み。`y-as-u-16/ios-certificates` を他アプリと共有している
- **プロファイル**: 「このアプリをこのチームが配信してよい」という Apple の許可証。本体（`com.egi-engineer.Liftra`）・ウィジェット拡張（`com.egi-engineer.Liftra.Widgets`）・Watch アプリ（`com.egi-engineer.Liftra.watchkitapp`）で3本要る

**バージョン（`MARKETING_VERSION`）は本体・ウィジェット・Watch アプリの3か所にある。** 上げるときは必ず3つを同時に変える。ずれると App Store Connect が弾く。`project.pbxproj` にはテスト用も含めて 10 か所あるので、全部そろえる。ビルド番号は CD が全ターゲットまとめて書き換える。

### Secrets の登録

リポジトリに次の9つを登録する。`ADMOB_` の2つは Liftra 専用、ほかは全アプリ共通の値。

| Secret | 中身 |
|---|---|
| `DEVELOPMENT_TEAM` | Apple Developer の「メンバーシップの詳細」にあるチーム ID |
| `MATCH_GIT_URL` | 証明書リポジトリの SSH URL |
| `MATCH_DEPLOY_KEY` | 証明書リポジトリの読み取り用 SSH 秘密鍵 |
| `MATCH_PASSWORD` | 証明書リポジトリの暗号化パスフレーズ |
| `APP_STORE_CONNECT_KEY_ID` | App Store Connect API のキー ID |
| `APP_STORE_CONNECT_ISSUER_ID` | 同じ画面の Issuer ID |
| `APP_STORE_CONNECT_API_KEY` | キーの .p8 ファイルの中身 |
| `ADMOB_APP_ID` | AdMob のアプリ ID（途中が `~`） |
| `ADMOB_BANNER_UNIT_ID` | AdMob のバナーの広告ユニット ID（途中が `/`） |

1行の値は `gh secret set <名前> -R y-as-u-16/Liftra` を実行し、聞かれたら貼り付ける（コマンドに値を書くとシェル履歴に残る）。**複数行の鍵はコピペせず、ファイルから流し込む。** 改行が壊れると CI で分かりにくいエラーになる。

```bash
gh secret set MATCH_DEPLOY_KEY -R y-as-u-16/Liftra < <.pub の付かない秘密鍵>
gh secret set APP_STORE_CONNECT_API_KEY -R y-as-u-16/Liftra < <AuthKey_キーID.p8>
```

.p8 は App Store Connect から1回しかダウンロードできない。

### ローカルで fastlane を実行する

Ruby は `.ruby-version` の版（3.3.11）を rbenv などで入れておく。

値は 1Password に置き、1Password CLI（`op`）で実行時だけ取り出す。手入力が要らず、値がファイルや画面に残らない。

1. 1Password に項目を作る。フィールド名は環境変数名と同じにする（`DEVELOPMENT_TEAM` / `MATCH_PASSWORD` / `APP_STORE_CONNECT_KEY_ID` / `APP_STORE_CONNECT_ISSUER_ID`）。.p8 は `op document create` でファイルごと預ける
2. リポジトリ直下に `.env.fastlane` を作り、値の代わりに参照（`op://保管庫/項目/フィールド`）を書く。gitignore 済み

```bash
DEVELOPMENT_TEAM=op://<保管庫>/<項目>/DEVELOPMENT_TEAM
MATCH_GIT_URL=<証明書リポジトリの SSH URL>
MATCH_PASSWORD=op://<保管庫>/<項目>/MATCH_PASSWORD
APP_STORE_CONNECT_KEY_ID=op://<保管庫>/<項目>/APP_STORE_CONNECT_KEY_ID
APP_STORE_CONNECT_ISSUER_ID=op://<保管庫>/<項目>/APP_STORE_CONNECT_ISSUER_ID
APP_STORE_CONNECT_API_KEY=op://<保管庫>/<.p8 の項目>/<.p8 のファイル名>
```

3. `op run` で包んで実行する。**fastlane の `--env fastlane` は付けない。** 付けると fastlane がファイルを読み直し、差し込まれた値を `op://` の文字列で上書きする

まず、何も作らない `next_build_number` で鍵とアプリ登録が正しいか確かめる。TestFlight の最新ビルド番号 + 1 が表示されれば OK。

```bash
bundle install
op run --env-file=.env.fastlane -- bundle exec fastlane next_build_number
```

次に、プロファイルを作る。

```bash
op run --env-file=.env.fastlane -- bundle exec fastlane setup_certificates
```

**`setup_certificates` はローカルで1回だけ実行する。** CI からは実行できないようにしてある。CI から作り直させると、証明書を共有する他アプリの署名まで壊れる。

## 広告（Issue #119）

### AdMob の ID

本番の ID は公開リポジトリに載せない。ビルド設定ごとに xcconfig で分ける。

- **Debug**: `Config/Debug.xcconfig`。Google のテスト用 ID が入っているので、clone したままで動く
- **Release**: `Config/Release.xcconfig`（gitignore 済み）。**無いと Release ビルドと手元の `fastlane beta` が失敗する。** `Config/Release.xcconfig.example` を写して作る。写したままなら広告は出ない。アプリ ID を空にすると、起動時に SDK がアプリを落とす
- **CD**: Secrets から `scripts/write-release-config.sh` が作る。未設定・形の違い・テスト用のまま・2つが別アカウントのどれかなら、配信を最初に止める

### 配布元ごとの広告（Issue #143）

自分たちの動作確認で本番の広告を出さないよう、TestFlight 版にはテスト用の広告を出す。TestFlight のビルドはそのまま App Store に出せるため、ビルド時には分けられない。起動後、広告の準備を始めるときにレシートのファイル名（`Bundle.main.appStoreReceiptURL` の末尾）で見分ける。

| 版 | レシートの名前 | 出る広告 |
|---|---|---|
| Debug ビルド | 見ない | テスト用（`Config/Debug.xcconfig` の ID） |
| TestFlight | `sandboxReceipt` | テスト用（`AdsConfiguration` に書いた Google 公開の ID） |
| App Store | `receipt` | 本番（`Config/Release.xcconfig` の ID） |
| 分からない | それ以外 | 出さない。同意や追跡の確認も出さない |

- 本番の枠 ID が空なら、どの版でも出さない
- **ファイルがあるかどうかでは判定しない。** TestFlight では、名前だけあってファイルが無いことがある
- **`appStoreReceiptURL` は iOS 18 から非推奨で、ビルドで警告が出るが、承知のうえで使う。** 代わりの `AppTransaction.shared` は、通信や App Store へのサインインが要ることがあり、TestFlight で失敗した報告もあるため使わない。根拠は Issue #143 のコメント
- 読み取りは数秒止まることがあるため、画面のスレッドの外で行う
- **App Store の審査でも `sandboxReceipt` になるとされ、審査員にはテスト広告が見える見込み。** 提出するときは審査メモに書く
- どう判定したかは、Mac の「コンソール」アプリで `Distribution:` を探すと分かる（サブシステム `com.egi-engineer.Liftra`、カテゴリ `Ads`）

### 出る順番

ヨーロッパなどの同意（UMP）→ 追跡の確認（ATT）→ 広告の読み込み。同意を断った人には追跡を聞かず、そのまま広告を読み込む（Google 側で、機能を限った広告になる）。最初のトレーニングを終えてホームに戻ったあとに始め、記録中は始めない（確認が割り込んだり、枠が途中で開いて内容がずれたりするため）。順番の決まりは `AdsGate` にある。

### 確かめるときの起動引数（DEBUG ビルド）

- `-LiftraDemoAds YES`：デモデータでも広告を出す。既定では出ない（App Store のスクリーンショットに使うため）
- `-LiftraDebugEEA YES`：ヨーロッパからの利用として扱い、同意画面を出す。シミュレータでだけ効く

確認の画面は1回しか出ない。もう一度見るにはアプリを削除して入れ直す。

## 広告オフのサブスクリプション（Issue #120）

月額の自動更新サブスクリプションで、登録中は広告がすべて消える。特典は広告オフだけ。決めた内容は `docs/design.md` の10章。

### 作り

`Liftra/Integrations/Purchases/` にある。

- `AdFreeStoreClient`：StoreKit 2 の呼び出し。署名を確かめられない取引は認めない
- `AdFreeStore`：登録の状態。「まだ確かめていない」「登録中」「登録なし」の3つを持つ
- 広告を出すのは「登録なし」と分かったときだけ。それまでは、広告の SDK も、同意（UMP）と追跡（ATT）の確認も始めない。判定は `AdsGate` の `allowsAds` に集めてある
- 「登録中」だけは端末に覚えておき、次の起動の最初から使う。それ以外は、確かめ終わるまで「まだ確かめていない」で始まる。覚えた値はつなぎで、起動のたびと前面に戻るたびに `Transaction.currentEntitlements` で確かめ直す
- 更新・返金・承認待ち（Ask to Buy）の成立は `Transaction.updates` で受け取る
- **期限切れは、アプリが問い合わせるまで StoreKit から知らせが来ない**（`Transaction.updates` にも `Product.SubscriptionInfo.Status.updates` にも。iOS 27.0 のシミュレータで確認）。前面に戻るたびの確認で拾う。開いたままなら、次に戻ったときに広告が戻る

商品 ID は `liftra.pro.monthly`。**App Store Connect に登録すると変えられない。** 登録するまで、購入画面には「いまは登録を受け付けられません」と出る。

### 偽の決済で試す

`LiftraTests/StoreKit/Liftra.storekit` は、Xcode の中だけで使う偽の App Store の設定。お金はかからない。

- Xcode で Run（⌘R）すると使われる（`Liftra` スキームの Run に指定してある）。期限切れや返金は、Xcode の Debug → StoreKit → Manage Transactions で起こす
- `simctl launch` や、ホーム画面のアイコンから開いたときは使われない
- 自動テストは `LiftraTests/StoreKit/AdFreeStoreKitTests.swift`。同じ設定を `SKTestSession` で読む
- iOS 26.5 のシミュレータでは、コマンドから動かすと偽の App Store に設定が届かないため、iOS 27 より前ではこのテストを飛ばす（2026-12-27 に確認）
- **CI でも動かさない。`AdFreeStoreClient` を変えたら、手元の iOS 27 のシミュレータで動かす。** CI の端末は毎回まっさらで、最初の購入で iOS が Apple Account のサインインを求めたまま返事をしない。先に 1 回購入してアプリを起動し直せば避けられるが、それでも 3 台中 1 台で返金のテストが時間切れになった（2027-01-01 に CI の iOS 27.2 で確認。#171）
- 手元でも、新しく作ったシミュレータでは 1 回目が最初の購入で時間切れになった。もう一度動かすと通った（2027-01-01 に iOS 27.0 で確認）
- テストのターゲットにだけ入れてあり、アプリには入らない。`Liftra/` の下には置かない（置くとアプリに入る）

価格や名前をここで変えても、本物の App Store には反映されない。App Store Connect 側も合わせて変える。

## App Store の掲載情報

掲載テキストは `fastlane/metadata/`（`ja`・`en-US`）、設定は `fastlane/Deliverfile`。BaseMatch・Cookory と同じ形。

手動の GitHub Actions（`.github/workflows/store.yml`）で、`main` の内容を App Store Connect へ送る（#165）。鍵は CD と同じ Secrets を使う。

```bash
gh workflow run store.yml --ref main -f target=確認だけ
gh workflow run store.yml --ref main -f target=説明文
gh workflow run store.yml --ref main -f target=バージョンを作る -f version=1.1.0
gh workflow run store.yml --ref main -f target=ビルドの差し替え -f version=1.1.0 -f build=46
gh workflow run store.yml --ref main -f target=審査に提出 -f version=1.1.0 -f build=46
```

- Actions タブ → Store → Run workflow でも動かせる。「確認だけ」は、版の状態・付いているビルド・手元との違いを表示するだけで、何も変えない
- 「画像」も同じワークフローから送る。用意のしかたと、失敗したときのやり直し方は `docs/SCREENSHOTS.md`
- **審査待ち・審査中・公開済みの版には送れない。** 何も変えずに失敗する
- 送ったあと、登録された文が手元と同じかまで確かめる。途中で失敗したら、もう一度動かせばよい
- **「バージョンを作る」は、次の版の入れ物を作る（#167）。** 公開が終わっていない版（編集中・審査待ち・審査中・公開待ちなど）があるとき、番号の形が違うとき、今ある版以下の番号のときは、何も変えずに失敗する
  - 使う順番: 前の版が公開される → バージョンを作る → `release_notes.txt` などと `MARKETING_VERSION` を直し、PR で `main` に入れる → 「説明文」「画像」を送る → CD で配信する → 「ビルドの差し替え」→「確認だけ」で見直す →「審査に提出」（初めてのサブスクを出す版は、下の専用の手順）
  - アプリの `MARKETING_VERSION` と番号が違うと警告を出すが、版は作る。入れ物を先に作ってもよいため。配信の前にそろえる
  - 「版ができていることがあります」と出て失敗したら、ASC の画面で番号と公開方法（自動でリリース）を見る。版が無ければもう一度動かす
- 手元から送るときは `op run --env-file=.env.fastlane -- bundle exec fastlane upload_text_only`
- **説明文と一緒に、カテゴリ・著作権表記・公開方法（審査後に自動公開）も送られる。** 審査用の添付ファイルは送らず、画面で付けたものもそのまま残る（fastlane 2.243.1 のソースで確認。2.238.0 では消えていた）
- 説明文・画像・バージョンの作成・ビルドの差し替えでは、審査に提出されない。提出は「審査に提出」を選んだときだけ
- 価格・配信国・年齢制限・App Privacy は ASC 側で設定する（Deliverfile では触らない）
- 審査担当者向けの連絡先は `fastlane/metadata/review_information/` に置く（gitignore 済み）。Actions 上には無いが、ファイルが無ければ deliver は連絡先を送らないので、登録済みのものは消えない（fastlane 2.243.1 のソースで確認）。連絡先を変えるときは手元から送る
- プライバシーポリシーとサポートのページは、紹介サイト（https://y-as-u-16.github.io ）で公開する。本文はこのリポジトリに置かない。データの扱いを変えたら、サイト側のページも直す
- ページの URL は4か所にある: `fastlane/metadata/` の `privacy_url.txt`・`support_url.txt`、同じく `description.txt`（ポリシーだけ）、設定画面が開く `SupportSite.swift`、`PRIVACY.md`（ポリシーだけ）。変えるときは全部を直す（URL を確かめる `SupportSiteTests.swift` も）。利用規約（Apple の標準）の URL は `description.txt` と `SupportSite.swift` にある
- 初回のバージョンでは `release_notes` が赤字で「Skipping」と出る。失敗ではない（初回はリリースノートを送れない）

### ビルドの差し替えと審査への提出（Issue #169）

**「審査に提出」は、毎回オーナーの OK をもらってから動かす。** 審査に通ると、そのまま自動で公開される。本番ではどちらもまだ動かしていない（2027-01-01 時点）。

どちらもバージョン番号とビルド番号を渡す。ストアと合わなければ、何も変えずに失敗する。番号は数として比べるので、ストアの `1.0` とアプリの `1.0.0` は同じとみなす。

- **ビルドの差し替え**: 編集できる版（審査待ち・審査中・公開済みは不可）に、処理が終わっていて期限内の、同じバージョンのビルドだけを付ける。前と後の番号をログに出す
- **審査に提出**: 版と、付いているビルドが両方合ったときだけ提出する。ビルドの付け替えはしない。次のときも止まる
  - ビルドの暗号化の質問に答えていない
  - 終わっていない提出（審査待ち・審査中・取り消しの途中など）がある。作りかけか、差し戻されたものが 1 つだけなら、それを使う
  - 残っている提出に、この版のほかのもの（サブスクなど）が入っている
- **途中で失敗したら**: 「確認だけ」で版の状態を見る。`WAITING_FOR_REVIEW` か `IN_REVIEW` なら提出できている。そうでなければ、同じ番号でもう一度動かす。作りかけの提出が残っていても、新しく作らずに続きから提出する。**版が `READY_FOR_REVIEW`（提出に入っている）の間は、説明文・画像・ビルドの差し替えも止まる。** 同じエラーが続いて中身を直すときと、提出をやめるときは、先に ASC の画面の「App Review」で作りかけの提出を消す（API では消せないことがある）。差し戻された提出なら、消さずに画面で直す
- **前の実行の「Re-run jobs」は使わない。** 取り下げたあとに押すと、OK をもらっていない提出が起きうる。やり直すときも「Run workflow」から動かす
- **差し戻されたあとも「審査に提出」で再提出できる。** 新しい提出は作らず、残っている提出（`UNRESOLVED_ISSUES`）の項目を「解決済み」にして、同じ提出を送り直す
  1. 直したビルドを CD で上げ、「ビルドの差し替え」で付ける（画像や文だけの指摘なら、そちらを直して送る）
  2. Apple へ返信するなら、再提出の前に ASC の画面で送る。再提出すると、前のやりとりには返信が届かなくなる
  3. オーナーの OK をもらって「審査に提出」を動かす
  - 画面では同じ提出を「Resubmit to App Review」で送り直す（[Apple のヘルプ](https://developer.apple.com/help/app-store-connect/manage-submissions-to-app-review/manage-a-submission-with-unresolved-issues)）。**API でのやり方は Apple の文書に無く**、ほかのツールの成功の報告（[App-Store-Connect-CLI#4041](https://github.com/rorkai/App-Store-Connect-CLI/pull/4041)）をもとにしている。通らなければ（`項目が REJECTED` で止まったときなど）、画面で再提出する
  - **差し戻された提出から、版を外さない。** 外すと同じ提出には戻せない

#### 初めてのサブスク（#120）を出すとき

**初めてのサブスクは、新しいアプリの版と同じ提出に入れて、ASC の画面から出す。「審査に提出」は使わない。** このスクリプトは版だけを提出するので、サブスクが抜けたまま審査に出て、購入画面が動かない理由で差し戻されるおそれがある。Apple の文書も、初回は画面から出すよう書いている（[Apple の説明](https://developer.apple.com/documentation/appstoreconnectapi/submitting-subscriptions-and-subscription-groups-for-app-review)）。

1. 「ビルドの差し替え」までは、いつもどおり行う
2. ASC の画面で、サブスクとそのグループを「審査用に追加」し、新しい版と同じ提出に入れる
3. 提出の中身に「版・サブスク・グループ」の 3 つがそろっていることを見てから、画面で提出する

「審査に提出」は、サブスクの入れ忘れに気づけない。サブスクが作りかけの提出に入っていれば止まる想定だが、本番では確かめていない。2 つ目以降のサブスクは、版と別に出せる。

## 公開リポジトリの注意

- `DEVELOPMENT_TEAM` は `project.pbxproj` で空に保つ。Xcode で開くと書き戻されるので、Guards が落ちたら `git checkout -- Liftra.xcodeproj/project.pbxproj`
- Xcode で新規 Swift ファイルを作ると、先頭に実名入りの `// Created by ...` が入る。消してからコミットする（Guards が検出する）

## Phase 0：Siri 連携の検証（Issue #2）

### 実装したもの

| Intent | フレーズ（英語） | フレーズ（日本語） |
| --- | --- | --- |
| `LogSetIntent` | Log ‹種目› in Liftra | Liftraで‹種目›を記録 |
| `LogCurrentExerciseSetIntent` | Log a set in Liftra | Liftraでセットを記録 |
| `RepeatLastSetIntent` | Repeat last set in Liftra / Same again in Liftra | Liftraで前回と同じセットを記録 / Liftraでもう1セット |
| `UndoLastSetIntent` | Undo last set in Liftra | Liftraで直前のセットを取り消して |

- フレーズに埋め込めるのは種目（`AppEntity`）だけ。**重量と回数は Siri が続けて聞き返す**（App Shortcuts の仕様）
- 種目は正式名に加えてエイリアス（「ベンチ」「Bench」など）でも解決する。ひらがな・半角・空白の揺れも吸収する
- Phase 0 では Workout（セッション）を持たず、セットを直接保存している。Workout / WorkoutExercise は Phase 1 で導入する（設計書 7 章）
- Siri が日本語で「Liftra」を聞き取れない場合に備え、`Info.plist` の `INAlternativeAppNames` に「リフトラ」を登録してある

### 実機で確かめること（設計書 4.6）

実機にインストールし、**一度アプリを開いてから**試す（標準種目はアプリ初回起動時ではなく、最初の問い合わせ時に投入される）。結果は Issue #2 にコメントで残す。

- [ ] **1発話で取れるか**：「Liftraでベンチプレスを記録」→ 重量・回数を聞き返されて記録できる
  - [ ] 「Liftraでベンチプレス75キロ4回を記録」のように一気に言った場合、重量・回数まで取れるか（取れない想定。取れなければ聞き返しで運用）
- [ ] **AirPods から**：iPhone をポケットに入れたまま、AirPods 経由の Siri で記録できる
- [ ] **ロック中**：画面ロック中に記録できるか。ロック解除を求められるか（端末設定「ロック中に Siri を許可」に依存）
- [ ] **画面を開かずに**：記録時にアプリが前面に出てこない
- [ ] **日本語・英語**：端末の言語を切り替えて両方で記録できる。Siri の応答文がその言語になる
- [ ] **カスタム種目**：アプリで追加した種目名を Siri が認識する（追加直後に反映されるか、時間がかかるか）
- [ ] **アプリ名の聞き取り**：日本語 Siri が「Liftra」「リフトラ」を正しく聞き取るか
- [ ] **取り消し**：「Liftraで直前のセットを取り消して」で直前の1件だけが消える
- [ ] **画面への反映**：Siri で記録した後にアプリを開くと一覧に出ている（Siri 経由は波形アイコン付き）

### 既知の課題

- ~~保存先を開けないと起動時に落ちる~~ → Phase 1（#7）で `DependencyProvider` に置き換えた
- ~~「前回と同じ」「今の種目で記録」は読み取りと保存が別の操作~~ → Phase 1（#7）で `updateActive` の1操作にした
- ~~カスタム種目の重複チェックと追加が別の操作~~ → Phase 1（#7）で `insertUnlessDuplicate` の1操作にした
- **ロック中の実行を許可している**（`authenticationPolicy` は既定の `.alwaysAllowed`）。ジムで端末を出さずに記録するための意図的な選択だが、記録の取り消しもロック中にできる。実機検証の結果で見直す

### 検証結果で決めること

- 1発話で取れない場合：`LogCurrentExerciseSetIntent`（種目を保持して重量・回数だけ）を主経路にするか
- ロック中に使えない場合：ウィジェット・アクションボタン（設計書 4.7）の優先度を上げるか

## Phase 1：基盤・データ設計（Issue #5〜#8）

画面のスクショは `docs/screenshots/phase1-*.png`。

### 設計判断

- **保存の単位は Workout 集約。** 実施中トレーニングの読み取り〜変更〜保存は `WorkoutRepository.updateActive` の1操作で行う。変更内容は Domain の純粋な関数（`Workout.loggingSet` など）が決め、Repository（actor）は読み書きと直列化だけを担う。これで「同時に記録しても実施中が2件にならない」「前回と同じセットの読み取りと保存の間に取り消しが割り込まない」を保証する
- **Phase 0 の保存データは引き継がない。** 未配布のため、保存ファイル名を `Liftra.store` に変え、VersionedSchema は V1 から始める。PoC の `default.store` は読まれないだけで、起動は失敗しない
- **トレーニング未開始で記録したら、自動で開始する。** 設計書 4.5 は「開始するか確認」だが、ハンズフリーで使う場面で確認を挟むと手が止まる。Siri の確認ダイアログは Phase 3 で再検討する
- **セット0件で終了したトレーニングは「中止」（cancelled）にし、履歴と週の回数に数えない**
- **画面確認用のデモデータ**：DEBUG ビルドで `-LiftraDemoScenario <名前>` を付けて起動すると、メモリ上のストアにデモデータを入れて起動する。実データには触れない
  - `home`：直近3回だけ（スクショ用）
  - `activeWorkout`：トレーニングの途中
  - `history`：約1年ぶん。初心者期→分割期、停滞・ディロード・休暇の空白・詰まった週・メモ・セット種別などを含む（`App/DemoData+History.swift`）

### スクショの撮り方

App Store 掲載用は `docs/SCREENSHOTS.md`（UI テストで撮ってキャプションを合成する）。以下は設計書や Issue 用に1枚撮るとき。

```bash
xcrun simctl status_bar booted override --time 9:41 --batteryState charged --batteryLevel 100
xcrun simctl launch booted com.egi-engineer.Liftra -LiftraDemoScenario home
xcrun simctl io booted screenshot docs/screenshots/<名前>.png
```

## Phase 2：分割法と記録画面（Issue #10・#11）

### 設計判断

- **分割法 = ルーティンの並び。** 分割法という入れ物は作らず、ルーティン（「胸の日」など）を並び順つきで持つ。並び順そのものが分割法になる。複数の分割法を切り替える使い方は少ないため（YAGNI）
- **ルーティンは対象部位を持つ。** トレーニングをルーティンから始めると、種目の追加画面はその部位で絞り込む
- **メニューに種目を足すと、その主な部位が対象部位に入る**（#114）。補助の部位は入れない（関係の薄い部位まで点くため）。種目を外しても自動では外さない（手で選んだ部位と区別できないため）
- **次の日** = 直近に完了したトレーニングのルーティンの次（最後なら先頭に戻る）。ルーティン無しで記録した日は飛ばして、その前を見る
- **ひな形**（上半身/下半身、Push/Pull/Legs、4分割）の名前は利用者向けの文言なので Presentation に置き、Domain には値として渡す（ARCHITECTURE.md #3）
- **予定のセット** = 完了日時の無い WorkoutSet。ルーティンから始めると予定のセットが並ぶ。Siri で記録すると、その種目の最初の予定のセットを埋める
- **記録中に足した種目は、今の種目の次に入る**（#123）。記録中に足すのは「すぐやりたい」ときが多いとみて、並べ替えの手間を無くすため。続けて足したら足した順に並べる。今の種目を終えた後に足したものはすぐ始める種目とみて、先に足した種目より前に入れる。記録を始める前（予定を組む間）と、全部終わった後は末尾に入れる。Siri で足した種目は末尾のまま
- **やる順番は、今の種目から下へ進み、末尾まで行ったら先頭に戻る**（#123）。並び順の先頭から探すと、上に飛ばした種目があるときに、足した種目が次にならないため。iPhone・Watch・通知のどれも `Workout.upcomingExercises` を使う。「最後に回す」も一覧の末尾ではなく、この順番の最後に置く
- **取り消しは「完了を外す」。** 予定のセットとして残すので、間違えて取り消しても値は失われない
- **セットの順番は、どの画面でも sortOrder の順**（#127）。詳細と自己ベストだけ完了日時の順にすると、チェックを付け直したときに記録画面と食い違うため。完了日時は「直前のセット」を選ぶときと、時刻で探すときにだけ使う
- **終了時**、予定のまま残ったセットと、完了セットの無い種目は保存しない。種目を多めに入れて、空いているマシンのものだけやる使い方があるため、手つかずの種目が残るだけでは確かめない（#145）。ルーティンは変わらないので、次に始めるとまた並ぶ
- **種目を選んでも並び順は変えない**（#145）。変えるのは今の種目（`activeExerciseID`）だけで、その後の順番は上の決まりのまま
- **まとめから「続きから記録」に戻るときは、残していた予定も戻す**（#145）。手つかずの種目を確かめずに終えられるので、誤って押しても元に戻せるようにする。終える直前の内容は画面が持つだけで保存しない。まとめを閉じた後や履歴からの再開では戻らない
- **記録中に足した種目は、自動ではルーティンに入れない**（#146）。その日だけの種目もあるため、まとめで選んだものだけ入れる
- **標準の種目の別名は、起動時に同梱データへ合わせる**（#147）。別の種目に移した別名が投入済みの端末に残ると、検索と Siri が前の種目を選ぶため。部位は利用者が変えていないときだけ合わせ、名前は変えない
- **同梱の種目と自作の種目の名前が重なったら、自作の側を同梱の種目に変える**（#148、`DuplicateExerciseMerger`）。ID を変えないので、記録・ルーティン・メモがそのまま付いてくる。すでに2つに分かれている種目は、記録の参照先を書き換えて1つにする
  - 比べるのは正式名どうしだけ（表記の揺れは `ExerciseMatcher` でそろえる）。別名まで見ると、別の種目をまとめるおそれがある
  - 利用者が決めた部位・記録方式・休憩時間・メモを優先する。まとめる種目がどれも削除済みなら、記録をつないだまま非表示にしておく。どれかが表示中なら一覧に残す
  - 両方にメモがあれば改行でつなぐ。200字を超えたメモは、直すときも元の長さまで許す（開いただけで後ろが消えるのを防ぐ）
  - 起動時、リポジトリを作る前に1回だけ行う。各リポジトリは別々の `ModelContext` を持つので、読んだ後に書き換えると古い参照で上書きされうる
- **記録画面の表に、前回と今回の推定1RMを出す**（#149）。重量が「挙げた重さ」の種目の、ウォームアップ以外だけ。自重に足した重りと補助では、挙げた重さが分からない
- **スキーマ V1 は最初の配布（TestFlight）までは変えてよい。** 配布後は V2 を足して移行する（ARCHITECTURE.md）

### Phase 2 の既知の課題

- **表は文字を最大級に大きくすると窮屈になる**（列幅が固定）。入力欄の高さは 44pt にしたが、アクセシビリティ用の大きな文字では縦並びに切り替える対応が要る（Phase 5 の UI 調整で対応）
- **休憩タイマーは未実装**（Phase 3、設計書 5 章）

## Phase 3：休憩タイマーと Live Activities（Issue #13・#14）

### 設計判断

- **休憩は Workout 集約の一部**（`Workout.rest`：開始時刻・終了予定時刻・対象種目）。終了予定時刻だけを保存し、残り時間は表示のたびに計算する（設計書 5 章）。アプリが止まっていても、開き直せば残り時間が正しく出る
- **セットの完了で自動的に休憩が始まる。** 画面と Siri のどちらで完了しても Domain の同じ関数を通るので、開始の決まりは1か所にある
- **通知と Live Activity は、保存の後に「実施中トレーニングの最新の値」から合わせる。** 保存口（`updateActive`）を包むデコレーター `NotifyingWorkoutRepository` が、保存した値を `ActiveWorkoutEffects`（actor）に渡し、通知・Live Activity・画面への知らせを1件ずつ処理する。Siri・画面・Live Activity のボタンのどこから変えても、通知と表示が食い違わない
- **通知の許可は、記録画面を開いたときに求める。** Siri からバックグラウンドで動いているときは許可ダイアログを出せないため

## Apple Watch 対応（#90〜#96）

設計は [watch.md](watch.md)。

### 実機で確かめること（#91）

シミュレーターでは Smart Stack に Live Activity を出せないため、ペアリングした実機（iOS 18 / watchOS 11 以降）で見る。見た目だけは `RestLiveActivitySnapshotTests` で PNG に書き出せる（`watch-01-smart-stack` など）。

- 休憩が始まると、Watch の Smart Stack に残り時間・セット数・次のセットが出る
- 休憩が終わると「休憩終了」に変わる
- iPhone のロック画面と Dynamic Island の表示が変わっていない

### Watch アプリ（#92〜#94）

`LiftraWatch` ターゲット。iPhone アプリに埋め込まれて一緒に配信される。iPhone の `ActiveWorkoutEffects` が保存のたびに `updateApplicationContext` で表示内容を送り、Watch は開いたときに `sendMessage` で最新の値を問い合わせる。

**シミュレーターでも送受信は確かめられる。** iPhone と Watch のシミュレーターをペアにし（`xcrun simctl pair <Watch> <iPhone>`）、両方にアプリを入れる。Watch アプリは自動では入らないので、ビルド結果の `Debug-watchsimulator/LiftraWatch.app` を `xcrun simctl install <Watch> ...` で入れる。iPhone で記録・休憩の延長・スキップ・終了をすると、数秒で Watch の表示が変わる。

実機で確かめること:

- 実施中は、種目・セット数・次のセット・前回値が出る
- 休憩中は残り時間のリングが出て、終わるとリングが消える
- 実施していないときは「iPhone でトレーニングを開始してください」が出る
- iPhone をロックしたまま記録しても、Watch を開くと最新になる

### Watch からの記録（#95・#96）

圏外での動きは、iPhone のシミュレーターだけを止めて（`xcrun simctl shutdown <iPhone>`）確かめられる。Watch で記録すると「iPhone に未反映 n 件」が出て、iPhone を起動し直してアプリを開くと1回だけ反映される。

実機で確かめること:

- Digital Crown で重量が 2.5kg ずつ、回数が1回ずつ変わる（シミュレーターの自動操作では回せない）
- 休憩中に Digital Crown を回すと画面がスクロールし、重量は変わらない。欄をタップすれば休憩中でも調整でき、休憩が終わると重量欄に戻る
- 重量が未設定（–）の欄をタップすると 0kg が入り、そこから Digital Crown で上げられる
- 記録したときと、反映できなかったときに手首が振動する
- iPhone をロックしたままポケットに入れていても、Watch からの記録がすぐ反映される
- iPhone から離れて記録し、戻ると1回だけ反映される。Watch アプリを閉じていても反映される

## 共有画像と文章のコピー（#130・#131）

### 設計判断

- **共有画像は `ImageRenderer` で SwiftUI の画面から作る。** 360pt 幅で組んで3倍で書き出し、横 1080px にする。色・文字サイズ・太字の設定はカードの側で固定し、端末の設定で画像が変わらないようにする
- **SNS の SDK は入れず、iOS 標準の共有画面（`ShareLink`）に PNG を渡す。** 送り先は利用者が選ぶので、アプリから直接は通信しない
- **写真は「追加」の許可だけを使う**（`NSPhotoLibraryAddUsageDescription`）。共有画面の「画像を保存」に必要で、無いと選んだ時点でアプリが落ちる
- 見た目の確認は `LiftraTests/Snapshots/WorkoutShareSnapshotTests.swift`。`TEST_RUNNER_LIFTRA_SNAPSHOT_DIR=<フォルダ>` を付けてテストすると、テストの実行言語の画像を書き出す。もう一方の言語は `-testLanguage en`（または `ja`）で実行する
