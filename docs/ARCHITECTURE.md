# Architecture

Liftra のレイヤー構成と依存ルール。**番号付きのルールは `scripts/check-architecture.sh` が CI（Guards）で検査する。** コード中のコメントからは「ARCHITECTURE.md #5」のように参照する。

## レイヤー

```
Liftra/
├── App/            起動・Composition Root（AppDependencies / DependencyProvider）・タブ構成・デモデータ
├── Core/           横断的な部品（Persistence: スキーマと ModelContainer、Localization: 文言、DesignSystem: 色・余白・部品）
├── Features/
│   └── <Feature>/
│       ├── Domain/        Entity・Repository の protocol・UseCase。フレームワーク非依存
│       ├── Data/          SwiftData の Model と Repository 実装（HealthKit などの外部ストアも）
│       └── Presentation/  View と ViewModel
├── Integrations/   アプリの外との出入口（入口: App Intents・Watch からの命令と問い合わせ。出口: 通知・Live Activities・Watch への表示内容・広告・購入）
└── Resources/      種目マスタ・文字列カタログ・アセット

Shared/             アプリと、LiftraWidgets（Widget Extension）・LiftraWatch の両方に入るもの。
                    Domain を持ち込まず表示用の値だけを受け取る（ルール10）
                    - 直下: ActivityAttributes・LiveActivityIntent・Live Activity の表示ビュー。
                      ビューは ActivityViewContext に依存させない（アプリ側で画像に書き出すため）。
                      ActivityKit を使うので LiftraWatch には入れない
                    - WatchSync/: iPhone と Watch がやり取りする命令とスナップショットの型

LiftraWatch/        Watch アプリ。iPhone のリモコン兼モニターで、表示と命令の送信だけを持つ（ルール9。docs/watch.md）
```

依存の向きは **外側 → Domain**。Domain は誰も知らない。

```
Presentation ─┐
              ├─→ UseCase（Domain）─→ Repository protocol（Domain）←── Data（実装）
Integrations ─┘
```

**画面から操作しても Siri から操作しても、同じ UseCase を通る**（設計書 6.2）。記録のルール（重量の範囲・種目の解決・保存の直列化）を1か所に保つため。

**広告（`Integrations/Ads/`）は、画面が直接使う。** 記録のデータに触れない表示だけの部品なので、UseCase を通さない。画面が使うのは `BannerAdSection`・`AdsConfiguration`・`AdsGate` までで、Google の SDK は `Integrations/Ads/` の外で import しない。

**購入（`Integrations/Purchases/`）も同じ扱い。** 画面が使うのは `AdFreeStore` までで、`Transaction` や `AppStore` を画面から直接呼ばない。画面で `import StoreKit` してよいのは、購入の確認画面とサブスクリプションの管理画面を出すためだけ。

## ルール

| # | ルール | 理由 |
| --- | --- | --- |
| 1 | Domain は SwiftUI / SwiftData / UIKit / AppIntents / HealthKit などを import しない | フレームワークを差し替えても Domain が巻き込まれない。単体テストが速い |
| 2 | Domain の型に `@Model` を付けない | 永続化の都合（Optional・既定値）が業務ルールに漏れる |
| 3 | Domain は利用者向けの文言を持たない。文言は `Core/Localization` に置く | 多言語化と Siri の読み上げを1か所で管理する |
| 4 | Presentation から SwiftData（`@Query` / `ModelContext` など）や HealthKit を直接使わない | 画面が DB の形に縛られる。Siri と別ルールの記録経路ができてしまう |
| 5 | Integrations（App Intents など）は UseCase だけを呼ぶ。Repository や SwiftData を直接触らない | Siri 経由の記録が画面と別のルールで保存されるのを防ぐ |
| 6 | Domain は Data・Presentation・Integrations・App の型を参照しない | 単一ターゲットでは import 不要なため、コンパイラが逆流を検出しない |
| 7 | Repository は集約単位（`WorkoutSetRepository`）。画面単位（`HistoryRepository`）にしない | 画面ごとに保存経路が増え、ルールが分散する |
| 8 | SwiftData の Model に unique 制約を付けず、全項目に既定値を置く | 将来の CloudKit 同期（設計書 13.2）が unique 制約と既定値なしの属性を受け付けない |
| 9 | `LiftraWatch/` は SwiftData・Repository・Domain の型を参照しない | データの正本は iPhone だけに置く。保存や記録のルールを Watch に持たせない（docs/watch.md 2章） |
| 10 | `Shared/` は Domain の型を参照しない | Shared はアプリにも入るため、Domain を参照してもアプリでは通ってしまい、ウィジェットや Watch のビルドで初めて壊れる |

## 並行性

- **Swift 6 言語モード**（厳格な並行性チェック）。ビルドが通れば、データ競合の多くはコンパイラが検出済み
- Repository の実装は **actor**。Siri と画面から同時に保存されても直列化される（設計書 8.4）。ただし `HealthKitDataRepository` は状態を持たず、`HKHealthStore` 自体がスレッド安全なので class のまま
- **Repository のインスタンスは `AppDependencies` で1つずつだけ作る。** actor を複数作ると、それぞれが別の順番待ち列を持つため直列化が効かない
- 「取得してから削除」のように2手に分かれる操作は、Repository の1メソッドにまとめる（`deleteLatest()`）。actor のメソッド同士の間には他の処理が割り込めるため
- 既定のアクター隔離は `MainActor` にしていない。Domain・Data・Intents は main 以外で動くため、既定を MainActor にすると全体に `nonisolated` が必要になる。ViewModel には明示的に `@MainActor` を付ける

## テスト

- **Swift Testing**（`@Test` / `#expect`）。テスト名は日本語で、何を保証するかを書く
- UseCase は `LiftraTests/Fakes/` のインメモリ実装で検証する。Fake 自体のテストも `Fakes/Tests/` に置く
- SwiftData の Repository はインメモリの `ModelContainer` で結合テストする
- Siri・AirPods・ロック画面の挙動は自動テストできない。`docs/DEVELOPMENT.md` のチェックリストで実機確認する
- Live Activity と共有画像の見た目は `LiftraTests/Snapshots/` で PNG に書き出す（PR のスクショ用。比較はしない。環境変数 `LIFTRA_SNAPSHOT_DIR` を渡したときだけ動き、CI では無効）

## 集約と書き込み口（Phase 1）

- **Workout は集約。** WorkoutExercise と WorkoutSet は Workout を通してだけ変える。変更は `Workout+Operations.swift` の純粋な関数（`loggingSet` / `removingLastSet` / `finished` など）が新しい値を返す形で書く。業務ルールはここに集まり、保存と切り離してテストできる
- **実施中トレーニングへの書き込みは `WorkoutRepository.updateActive` だけ。** 読み取り → transform → 保存を actor の1呼び出しで行う。transform は同期関数なので、途中に他の処理が割り込まない。UseCase に「読んでから別の呼び出しで書く」コードを書かない。終了したトレーニングを実施中に戻すのは `resumeCompleted` だけで、実施中が無いことの確認から保存までを同じく1呼び出しで行う（#124）
  - 例外は、起動時に重なった種目をまとめる `DuplicateExerciseMerger`（Core/Persistence、#148）だけ。どの Repository も作られる前に、記録・ルーティン・メモを1回の保存で書き換える
- **遅れて届く記録と取り消し（圏外の Watch など）は `WorkoutRepository.update(for:)` を通す。** 実施中なら `updateActive`、終了していれば `updateCompleted` に振り分ける。2手の間に続きが始まっていたら、もう一度 `updateActive` を試す。休憩の操作は終わったトレーニングには意味が無いので、実施中のものだけに効かせる。操作した時刻で適用する関数は `RemoteOperation.swift` に置く（docs/watch.md 2章）
- **Domain の値から SwiftData のモデルへの反映は `WorkoutMapper.apply` に閉じる。** 子は ID で突き合わせ、Domain から消えたものは削除する
- **スキーマを変えるときは VersionedSchema を足す。** `LiftraSchemaV1` は書き換えず、V2 と移行段を追加する（適用済みのスキーマを変えると既存のストアが開けなくなる）

## 起動失敗の扱い

ストアを開けなかったときは `fatalError` で落とさず、`DependencyProvider` が失敗を値として持つ。画面はその旨を表示し、Siri は読み上げる。Siri から呼ぶたびに理由の分からないクラッシュが続くのを避けるため。
