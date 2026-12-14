# Apple Watch 対応の設計（#90）

2026-12-10 に承認。実装は #91〜#96（7章）。

## 0. 3行まとめ

- **MVP は「Watch を iPhone のリモコン兼モニターにする」**。今のトレーニングを見る・セットを記録する・取り消す・休憩の残りを見る・iPhone が圏外でも記録しておく、の5つ。
- **データの本体は iPhone の SwiftData に1つだけ置き、Watch とは WatchConnectivity で「命令」と「表示用の値」をやり取りする。** Watch にデータベースは持たせない。
- **課金・外部サービスは不要。** 追加で要るのは Watch 用の署名プロファイル1つと、テスト用の実機 Apple Watch。

---

## 1. Watch でできると嬉しいこと（洗い出しと優先度）

「ジムでスマホを出さずに記録したい」を軸に、**セット間の 60〜120 秒で手首だけで完結するか**で評価した。

| # | やりたいこと | 嬉しさ | 実装の重さ | 判定 |
|---|---|---|---|---|
| A | 休憩タイマーを手首で見る・終わったら振動 | 高 | **ほぼゼロ**（後述） | **MVP** |
| B | 今のトレーニング（種目・次のセット・前回の記録）を見る | 高 | 中 | **MVP** |
| C | セットを記録する（前回と同じ / 重量・回数を少し変えて） | **最高** | 中 | **MVP** |
| D | 直前のセットを取り消す | 高（押し間違いの保険） | 小 | **MVP** |
| E | iPhone が手元にないときも記録しておき、後で反映 | 中〜高 | 中 | **MVP** |
| F | Watch の Siri から記録（「ベンチ 60kg 10回」） | 中 | 中〜大・不確実 | 次期 |
| G | 心拍数・消費カロリーを取る（ワークアウトセッション） | 中 | 大（ヘルスケア連携と二重記録の整理が要る） | 次期 |
| H | Watch からトレーニングを開始（ルーティン選択） | 中 | 中 | 次期 |
| I | 文字盤のコンプリケーション（ワンタップで起動） | 中 | 小〜中 | 次期 |
| J | 回数の自動カウント（センサー） | 低 | 非常に大 | 見送り |

### A がほぼタダな理由

iOS 18 + watchOS 11 以降、**iPhone の Live Activity（休憩タイマーの表示）は Watch の Smart Stack（文字盤を回すと出るカードの列）に自動で出る**。Liftra は最低対応が iOS 18 なので、今すでに Watch に出ているはず。休憩終了の通知も、iPhone がロック中なら Watch に転送されて振動する。

やるのは2つだけ:
1. 実機で「今どう見えるか」を確認する
2. `.supplementalActivityFamilies([.small])`（Watch 用の小さいレイアウトを用意したと OS に伝える設定）を付け、Watch 向けに見やすい表示を作る。`.small` は Watch 専用ではなく、iOS 26 以降は CarPlay などでも使われうるため、ボタンを載せない読み取り専用の表示にする

これは **Watch アプリ本体を作らなくてもできる** ので、最初の1本目に向いている。

### MVP の画面イメージ（Watch アプリ）

```
┌───────────────────┐
│ ベンチプレス   2/3 │  ← 種目とセット数
│ 60 kg × 10 回      │  ← 次のセット（前回値から）
│ 前回 57.5kg×10     │
│ [ 記録 ]           │  ← 大きいボタン1つ
│ −/+ はクラウンで調整│
└───────────────────┘
  休憩中は残り時間のリングに切り替わる
```

- 操作は**「そのまま記録」を最短1タップ**にする。重量・回数の調整は Digital Crown（横のダイヤル）で。
- 種目の追加・入れ替え・ルーティン編集は **iPhone でやる**（Watch の小さい画面で頑張らない）。

---

## 2. iPhone とのデータの受け渡し方式

### 用語

- **WatchConnectivity**: iPhone と Watch のアプリ同士が Bluetooth / Wi‑Fi で直接メッセージを送り合う Apple 標準の仕組み。サーバー不要・無料。
- **App Group**: 同じ端末の中でアプリと拡張機能（ウィジェットなど）がファイルを共有する仕組み。**iPhone と Watch は別の端末なので、両者の共有には使えない。**
- **CloudKit**: iCloud を経由したデータ同期。

### 比較

| 方式 | しくみ | 良い点 | 困る点 |
|---|---|---|---|
| **① WatchConnectivity でリモコン化（推奨）** | Watch は「記録して」という命令を送るだけ。iPhone が既存の UseCase で保存し、最新の表示用データを Watch に送り返す | ・データの持ち主が iPhone だけなので**食い違いが起きない**<br>・記録ルール（重量の範囲・保存の直列化）が**画面・Siri・Watch で1か所に揃う**（`docs/design.md` の 6.2 の方針そのまま）<br>・スキーマ変更（データ移行）は iPhone だけで済む | ・iPhone が近くにない（Bluetooth/同じ Wi‑Fi 圏外）と即時には反映できない → 圏外の間の命令を預かる「保留キュー」（#96）で補う |
| ② Watch にも SwiftData を持ち、WatchConnectivity で双方向同期 | 両方にデータベースを置き、差分を送り合う | 単体でも全部見られる | ・**同期と衝突解決を自作**することになり、バグの温床<br>・スキーマ移行を2台分やる |
| ③ 両方に SwiftData + CloudKit 同期 | iCloud 経由で両端末が同じデータを持つ | 同期処理は Apple 任せ。将来の「iCloud 同期」（`docs/design.md` の 13.2 Phase 2）とまとまる | ・反映に**数秒〜数分**かかることがあり、セット間の操作には遅い<br>・iCloud 未ログインのユーザーでは動かない<br>・iCloud 同期そのものの設計（既存データの移行など）が先に要り、Watch 対応が大きく遅れる |
| ④ App Group | — | — | 端末をまたげないので**候補外** |

### 推奨: ① WatchConnectivity でリモコン化

理由:
1. **データの正本を1つにできる。** 記録の食い違い・二重記録が構造的に起きない。
2. **既存の設計とまったく同じ形。** Watch からの命令は「Siri からの命令」と同じく Integrations（外からの入口）で受け、UseCase を呼ぶだけ。新しい保存経路を作らない。
3. **小さく始めて、③に乗り換えられる。** 将来 iCloud 同期を入れたら、Watch 単体モードを足すときに③を検討すればよい。①の命令とデータの形はそのまま使い回せる。

### 送るもの（3種類）

| 向き | 使う API | 中身 | 性質 |
|---|---|---|---|
| Watch → iPhone | `sendMessage`（即時。iPhone アプリが裏で起こされる） | 命令: 記録 / 前回と同じ / 取り消し / 休憩スキップ・延長。**命令 ID と実施時刻を必ず付ける** | 返事（成功・失敗の理由）を受け取れる。iPhone が保存した後に返事だけ失われることもあるため、送り直しは同じ命令 ID で行う |
| Watch → iPhone（圏外時） | `transferUserInfo`（届くまで OS が預かる） | 同じ命令（命令 ID と実施時刻も同じもの） | 後で必ず届く。**同じ命令が2回届いても1回分だけ記録**するよう、命令 ID で重複を弾く |
| iPhone → Watch | `updateApplicationContext`（常に最新1件だけ保持） | 表示用スナップショット（その時点の表示内容をまとめた値）: 種目名・次のセット・前回値・休憩の終了時刻 | 古いものは自動で捨てられる |

文言（「セット 2 / 3」など）は既存の Live Activity と同じく **iPhone 側で組み立てて送る**。Watch に多言語の文言ロジックやドメインを持ち込まないため。

### 圏外記録（E）を MVP に入れる理由

- ジムでスマホを**ロッカーに入れる**と届かない（Bluetooth は約 10m。同じ Wi‑Fi に繋がっていれば届く場合もある）。
- 「スマホを出さない」の主目的に直結するため MVP に入れた。最後の Issue（#96）に分けてあるので、外しても他に影響しない。

---

## 3. 既存コードへの影響

### 3.1 ターゲットとフォルダ

```
Liftra/                  （Integrations に受け口を足し、App の ActiveWorkoutEffects から送信を呼ぶ）
  Integrations/
    WatchConnectivity/   ← 新設。Watch からの命令を受けて UseCase を呼ぶ
Shared/
  WatchSync/             ← 新設。命令とスナップショットの型（Codable: そのままデータに変換して送受信できる Swift の型）。iPhone と Watch の両方に入る（Shared の既存ファイルは Live Activity 用なので Watch には入れない）
LiftraWatch/             ← 新設。Watch アプリ本体（SwiftUI の画面 + 送受信）
```

- Watch アプリは Xcode の **「Watch App for iOS App」（1ターゲット構成）** で作る。iPhone アプリの中に埋め込まれて一緒に配信される。
- Bundle ID は `com.egi-engineer.Liftra.watchkitapp`。**後から変えられない**ので、作成前に確定させる。
- 最低対応は **watchOS 11**（iOS 18 とペアになる世代）。

### 3.2 依存方向（`docs/ARCHITECTURE.md` / `scripts/check-architecture.sh`）

既存ルールはそのまま有効で、追加するのは次の3つ:

| 新ルール | 内容 | 理由 |
|---|---|---|
| 9 | `LiftraWatch/` は SwiftData・Repository・Domain の型を参照しない | Watch は「表示と命令だけ」。保存ルールを Watch に持たせない |
| 10 | `Shared/` は Domain の型を参照しない | 今は文章上の約束だけで検査していない。Watch でも使うので機械検査にする |
| 5 の対象拡大 | `Integrations/WatchConnectivity/` も「UseCase だけを呼ぶ」 | フォルダを Integrations 配下に置けば**既存の検査がそのまま効く**（スクリプトの変更は不要） |

`check-architecture.sh` は grep による文字列検査なので、`LiftraWatch` と `Shared` を検査対象に加える数行の追加で済む。Guards（依存方向と機密情報を検査する GitHub Actions のワークフロー）は Linux のまま。

### 3.3 ドメイン層は共有できるか

- **技術的には共有できる。** Domain の全ファイルが `import Foundation` 以外を import しておらず、watchOS でもそのままコンパイルできる。
- **ただし MVP では共有しない。** 推奨方式①では Watch は計算も保存もしないため不要。共有すると Watch のビルド時間とアプリサイズが増え、「Watch 側で勝手にルールを判断する」余地も生まれる。
- 将来③（Watch 単体モード）に進むときは、Domain をローカルの Swift Package（複数ターゲットで共有できる部品の単位）に切り出して共有する。その下準備は今の構成で既にできている。

### 3.4 既存機能との関係

| 既存機能 | 影響 |
|---|---|
| **UseCase** | 変更なし。Watch の命令は `LogCurrentExerciseSetUseCase` / `RepeatLastSetUseCase` / `UndoLastSetUseCase` / `RestTimerUseCase` をそのまま呼ぶ |
| **記録経路（`RecordSource`）** | 既に `.appleWatch` がある。Watch からの記録はこれで保存する（後で利用割合を分析できる） |
| **保存後の副作用（`ActiveWorkoutEffects`）** | ここに「Watch へ最新スナップショットを送る」を1つ足す。Live Activity・通知と同じく、**保存のたびに最新の値から合わせ直す**既存の流儀に乗る |
| **Live Activity / ウィジェット** | Watch 用小レイアウトを足すだけ（#91）。ロジックは変えない |
| **App Intents（Siri）** | 変更なし。Watch で Siri を使う（F）は次期。理由: Watch の Siri で動かすには Watch アプリ側にも Intent を用意し、そこから iPhone に命令を転送する二段構えになる見込みで（要実機確認）、検証コストが大きい。**AirPods + iPhone の Siri は今のままジムで使える** |
| **ヘルスケア連携** | MVP では触らない。心拍数を取る（G）と Watch もワークアウトを Health に保存するため、iPhone 側の書き出しと二重にならない設計が要る → 次期 |

---

## 4. CI/CD への影響

### 4.1 署名と fastlane match（署名の証明書を全アプリ共有の非公開リポジトリで管理する fastlane の機能）

| 作業 | どこで | 注意 |
|---|---|---|
| Apple Developer で App ID（アプリの識別名を Apple に登録したもの） `com.egi-engineer.Liftra.watchkitapp` を登録 | ブラウザ（ユーザー） | Bundle ID は変更不可 |
| `Matchfile` の `app_identifier` と `Fastfile` の `SIGNED_TARGETS` に Watch の Bundle ID を追加 | PR | 1行ずつ。`SIGNED_TARGETS` のキーは Xcode のターゲット名と一致させる |
| Watch 用のプロファイル（署名の許可証）を発行 | **ローカルの Mac で1回だけ** `op run --env-file=.env.fastlane -- bundle exec fastlane setup_certificates` | **証明書（共有の鍵）は作り直さない。** 既存の配布証明書を使って、Watch 用プロファイルが1つ証明書リポジトリに足されるだけ。CI は今のまま readonly |
| CI の `MATCH_DEPLOY_KEY` など Secrets | 変更なし | — |

- `increment_build_number`（agvtool -all）は全ターゲットを書き換えるので、Watch のビルド番号も自動で揃う。
- `update_code_signing_settings` のループに Watch ターゲットが加わるだけ。

### 4.2 TestFlight

- **Watch アプリは iPhone アプリに同梱されるため、アップロードは今まで通り1回。** 1日の上限への影響はない。
- テスターは iPhone の TestFlight からインストールし、Watch アプリ（iPhone の「Watch」アプリ）で Liftra を入れる。
- **App Store 審査に出すときは Watch のスクリーンショットが別途必要**（TestFlight には不要）。

### 4.3 CI の実行時間

- iPhone のスキームをビルドすると、埋め込まれた Watch アプリも一緒にビルドされる。**Build & Test は数分（目安 +2〜4 分）伸びる見込み**。CD も同程度。
- テストは今まで通り iPhone のシミュレーターだけで回す。命令の重複排除やスナップショット生成など**ロジックはすべて iPhone 側（`LiftraTests`）でテストできる**ように置く。Watch 側は画面と送受信だけなので単体テストは持たない。
- **リスク**: Xcode 15 以降、watchOS のプラットフォームは別ダウンロード扱い。macos-26 ランナーに入っていなければ `xcodebuild -downloadPlatform watchOS` の手順を足す必要があり、その場合さらに数分＋数 GB。最初の PR で実測して判断する。

---

## 5. 課金・外部サービス

- **追加の課金・外部サービスは不要。** WatchConnectivity は無料、サーバーも持たない。Apple Developer Program（既に加入済み）の範囲で収まる。
- **必要なもの: 実機の Apple Watch（watchOS 11 以降）と、それとペアリングした iPhone。** WatchConnectivity・Smart Stack・振動はシミュレーターでは十分に確かめられない。
- 将来③（CloudKit）を選んでも、個人アプリの規模なら iCloud の無料枠内に収まる見込み。

---

## 6. リスクと対策

| リスク | 影響 | 対策 |
|---|---|---|
| iPhone が圏外のときに記録が遅れる | 記録が後で反映される | 保留キュー（#96）。Watch 画面に「iPhone に未反映 n 件」を出す |
| 同じ命令が2回届く（再送） | セットが二重に記録される | 命令ごとに ID を付け、iPhone 側で処理済み ID を覚えて弾く。テストで保証 |
| Watch と iPhone の表示がずれる | 押したのに反映されない様に見える | 正本は iPhone。Watch は命令の返事と最新スナップショットで必ず上書きする |
| CI で watchOS プラットフォームが無い | CI が落ちる・遅くなる | #92 で実測し、必要なら導入手順を足す |
| Xcode が `DEVELOPMENT_TEAM` を Watch ターゲットにも書き戻す | Team ID が公開リポジトリに漏れる | 既存の Guards の検査が全ターゲットに効くことを #92 で確認する |
| Watch アプリの起動が遅い／手首を下ろすと文字盤に戻る | 操作が面倒 | MVP は「トレーニング中は最後のアプリに戻る」設定の案内で回避。根本対策はワークアウトセッション（G・次期） |

---

## 7. Issue 分割（PR は束ねる前提）

**PR 1本 = TestFlight 1回**。MVP は **PR 3本（TestFlight 3回）** にまとめる。

### PR-1: Watch の Smart Stack で休憩タイマーを見やすく（Watch アプリ不要）

| Issue | 内容 | 完了条件 |
|---|---|---|
| #91 | Live Activity に Watch 用の小レイアウト（`.small`）を足す | 実機 Watch の Smart Stack で残り時間と次のセットが読める。iPhone の表示は変わらない |

→ 他と独立しているので先に出せる。「Watch で休憩が見える」効果を最速で届ける。

### PR-2: Watch アプリの土台と「見る」

| Issue | 内容 | 完了条件 |
|---|---|---|
| #92 | Watch ターゲットの追加・署名（App ID / match / Fastfile）・CI 対応・アーキテクチャ検査（ルール9・10）・`docs/ARCHITECTURE.md` のルール表と `Shared/` の説明の更新 | CI と Guards が緑。空の Watch アプリが TestFlight 経由で実機に入る（PR-2 のマージ後に確認） |
| #93 | 送受信の土台: `Shared/WatchSync` の型、iPhone 側の受け口（Integrations）、保存後にスナップショットを送る | iPhone で記録すると Watch に届く（ログで確認）。型の変換はテストで保証 |
| #94 | Watch の「今のトレーニング」表示と休憩の残り時間 | 実施中は種目・次のセット・前回値・休憩リングが出る。実施していないときは「iPhone で開始してください」 |

### PR-3: Watch から「記録する」

| Issue | 内容 | 完了条件 |
|---|---|---|
| #95 | 記録・前回と同じ・取り消し・休憩スキップ／延長（Digital Crown で重量と回数を調整） | Watch から記録したセットが iPhone の履歴に `appleWatch` 経路で残る。失敗時は理由を表示 |
| #96 | 圏外時の保留キューと重複排除 | iPhone を圏外にして記録 → 圏内に戻すと1回だけ反映される。重複排除はテストで保証 |

### 次期（MVP の後に、使ってみて判断）

- Watch の Siri から記録（F）
- ワークアウトセッションで心拍数・カロリー（G）とヘルスケア二重記録の整理
- Watch からトレーニング開始・ルーティン選択（H）
- コンプリケーション（I）
- iCloud 同期と Watch 単体モード（方式③）

---

## 8. 決めたこと（2026-12-10）

1. **MVP の範囲**: A〜E（圏外記録を含む）
2. **データ方式**: ① WatchConnectivity でリモコン化。データは iPhone に残る
3. **Bundle ID**: `com.egi-engineer.Liftra.watchkitapp`
4. **進め方**: PR-1（Watch アプリ不要の休憩表示）を先に単独で出す
5. **この設計書**: `docs/watch.md` としてリポジトリに置く
