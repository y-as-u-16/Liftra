# Liftra 設計書 v1.1

Siriによる音声操作を最大の差別化要素とした、iOS向け筋トレ記録アプリ **Liftra** の設計書。

個人開発でのリリースと収益化を前提に、初期開発のコストを抑えつつ、将来的な機能拡張にも対応できる構成とする。

## 1. プロダクト概要

| 項目 | 内容 |
| --- | --- |
| アプリ名 | Liftra（ホーム画面・Siri で呼ぶ名前） |
| App Store 名 | 日本: `Liftra - 声で筋トレ記録` / 英語圏: `Liftra: Voice Gym Log` |
| Bundle ID | `com.egi-engineer.Liftra` |
| 対応OS | iOS 18以降（暫定） |
| 開発言語 | Swift |
| UIフレームワーク | SwiftUI |
| ターゲット | 日本・英語圏 |
| 対応言語 | 日本語・英語 |
| データ保存 | SwiftData |
| 認証 | 初期リリースでは不要 |
| バックエンド | 初期リリースでは不要 |
| 収益モデル | フリーミアム＋サブスクリプション |
| 初期収益目標 | 月間1万円 |

### 1.1 コンセプト

**スマホを触る時間を減らし、トレーニングに集中できる筋トレ記録アプリ。**

既存の筋トレ記録アプリでは、セット終了のたびにスマートフォンを操作し、重量・回数を入力する必要がある。

本アプリでは、洗練された記録UIに加えて、Siriによる音声入力を提供することで、この手間を最小化する。

### 1.2 ターゲットユーザー

- 習慣的に筋トレを行っている人
- 重量や回数の成長を可視化したい人
- 筋トレ中のスマートフォン操作を減らしたい人
- シンプルで直感的なアプリを好む人
- AirPodsなどのイヤホンを装着して筋トレする人

初心者から中上級者までを対象とするが、特に週2〜5回程度の筋トレを習慣化しているユーザーを主なターゲットとする。

## 2. 機能要件

### 2.1 機能一覧

| 機能 | 優先度 | リリース |
| --- | --- | --- |
| トレーニング開始・終了 | 必須 | MVP |
| 種目選択 | 必須 | MVP |
| 重量・回数・セット記録 | 必須 | MVP |
| Siri音声記録 | 必須 | MVP |
| インターバルタイマー | 必須 | MVP |
| トレーニング履歴 | 必須 | MVP |
| 前回の記録表示 | 必須 | MVP |
| カスタム種目作成 | 必須 | MVP |
| カレンダー表示 | 高 | MVP |
| 成長グラフ | 高 | MVP |
| トレーニングテンプレート | 高 | MVP |
| Live Activities | 高 | MVP |
| インタラクティブウィジェット | 高 | MVP |
| コントロールセンター・アクションボタン | 中 | MVP |
| ライト・ダークモード | 必須 | MVP |
| 日本語・英語対応 | 必須 | MVP |
| サブスクリプション | 高 | 正式リリース |
| Apple Watch連携 | 中 | Phase 2 |
| iCloud同期 | 中 | Phase 2 |
| Apple Health連携 | 中 | Phase 2 |
| AIトレーニング分析 | 低 | Phase 3 |
| Android対応 | 低 | Phase 3 |

## 3. 画面設計

### 3.1 ナビゲーション構成

下部タブバーを採用し、主要機能へ1タップでアクセスできるようにする。

タブ: **Home / History / Analytics / Settings**

### 3.2 ホーム画面

トレーニング開始までの導線を最短にする。直近の活動状況とテンプレートを表示する。

モック（初期案）:

```
Workout                         SUNDAY, NOVEMBER 29
THIS WEEK  2 / 3 Workouts       M T W T F S S（実施日にドット）
[ Start Workout ]
My routines
  Upper Body   5 exercises · 15 sets
  Lower Body   4 exercises · 12 sets
```

表示項目：

- 今週のトレーニング回数
- 週間トレーニング目標
- トレーニング開始ボタン
- 保存済みトレーニングテンプレート
- 直近のトレーニング結果
- トレーニング中の場合は再開ボタン

### 3.3 トレーニング記録画面

本アプリで最も利用頻度が高い画面。片手で操作できることを重視する。

モック（初期案）:

```
Upper Body   24:38 elapsed                    [Finish]

Bench Press  (Chest · Barbell)
SET  PREV     KG   REPS  ✓
1    75 × 4   75   4
2    75 × 4   75   4
3    75 × 4   75   4
+ Add Set

Incline Dumbbell Press   0 / 3 sets completed
+ Add Exercise

REST TIMER  02:14   [+30s]
```

基本仕様は以下とする。

- 前回の重量・回数を自動入力
- セット完了ボタンで即時保存
- セット完了後にインターバルタイマーを自動開始
- 種目・セットの追加、削除、並べ替え
- ウォームアップセットと通常セットの区別
- Siriから追加された記録の即時反映
- アプリ強制終了後もトレーニングを復元可能

### 3.4 履歴画面

モック（初期案）: 月カレンダー（November 2026）＋ RECENT WORKOUTS 一覧

```
Upper Body  Nov 27  15 sets · 58 min
Lower Body  Nov 24  12 sets · 46 min
Upper Body  Nov 20  15 sets · 54 min
```

過去のトレーニング一覧、カレンダー、詳細記録、記録の修正・削除、過去のトレーニングの複製を提供する。

### 3.5 分析画面

モック（初期案）:

```
ESTIMATED 1RM  Bench Press  85.0 kg  (+8.5 kg)
期間切替: 1M / 3M / 6M / 1Y / ALL
Max weight 75 kg   Total workouts 24
Muscle group volume: Chest / Back / Legs / Shoulders
```

分析対象は最大重量、推定1RM、総ボリューム、種目別成長推移、部位別セット数、トレーニング頻度、自己ベストとする。

推定1RMにはEpley式を採用する。ただし1回の場合は実際の重量を使用する。

```
1RM = 重量 × (1 + 回数 / 30)
```

総ボリュームは完了した通常セットの重量×回数の合計とする。自重種目や補助付き種目は別途集計ルールを設ける。

### 3.6 その他の画面

| 画面 | 内容 |
| --- | --- |
| 種目選択 | 検索・部位別・器具別フィルタ |
| 種目詳細 | 過去の記録・成長グラフ |
| 種目作成 | 名前・部位・器具・記録形式 |
| テンプレート編集 | 種目・セット数・重量・休憩時間 |
| トレーニング結果 | 時間・セット数・ボリューム・自己ベスト |
| Siriガイド | 音声操作方法・利用可能なコマンド |
| 課金画面 | 無料版とPro版の比較 |
| 設定 | 単位・テーマ・通知・データ管理 |

## 4. Siri連携設計

本アプリのコア機能。

Speech Recognitionによる独自の音声認識やLLM APIではなく、Apple標準の **App Intents** と **App Shortcuts** を利用する。

これにより、Siriやショートカットアプリからアプリの機能を呼び出せる。アプリ名を含む登録済みフレーズやパラメータ入力を通じた操作を基本とする。

### 4.1 音声操作イメージ

| ユーザー | Siri |
| --- | --- |
| トレーニングを開始して | トレーニングを開始しました。 |
| ベンチプレス75キロ、4回を記録して | ベンチプレス75キロ、4回を記録しました。休憩は3分です。 |
| 前回のベンチプレスの記録は？ | 前回は75キロ、4回を3セット行いました。 |
| 休憩を30秒延長して | 休憩時間を30秒延長しました。 |
| トレーニングを終了して | トレーニングを終了しました。合計15セットです。 |

上記は目標とするUXであり、実際に利用可能な発話形式は実機検証により確定する。

### 4.2 App Intent一覧

| Intent | 役割 |
| --- | --- |
| StartWorkoutIntent | トレーニング開始 |
| FinishWorkoutIntent | トレーニング終了 |
| LogSetIntent | 重量・回数を記録 |
| LogCurrentExerciseSetIntent | 現在の種目のセットを記録 |
| RepeatLastSetIntent | 直前と同じセットを記録 |
| UndoLastSetIntent | 直前の記録を取り消す |
| GetPreviousRecordIntent | 前回の記録を取得 |
| SelectExerciseIntent | 記録対象の種目を変更 |
| StartRestTimerIntent | 休憩タイマー開始 |
| ExtendRestTimerIntent | 休憩時間延長 |
| SkipRestTimerIntent | 休憩終了 |
| GetWorkoutStatusIntent | 現在の進捗を取得 |

### 4.3 パラメータ設計

```swift
struct LogSetIntent: AppIntent {
    static var title: LocalizedStringResource = "Log Set"

    static var openAppWhenRun = false

    @Parameter(title: "Exercise")
    var exercise: ExerciseAppEntity

    @Parameter(title: "Weight")
    var weight: Double

    @Parameter(title: "Reps")
    var reps: Int

    func perform() async throws
        -> some IntentResult & ProvidesDialog {
        // UseCaseを呼び出して記録を保存
        // インターバルタイマーを開始
        // Siri用の応答を返す
    }
}
```

上記はインターフェースの設計例であり、完成した実装コードではない。

種目は `AppEntity` として定義し、`EntityQuery` を通じて検索・解決できるようにする。

### 4.4 音声操作時の処理フロー

```
Siri 発話 → App Intent（パラメータ解決 / EntityQuery で種目解決）
        → UseCase（検証・保存・タイマー開始）
        → Repository → SwiftData
        → Live Activity / 通知の更新
        → Siri へダイアログ応答
```

### 4.5 Siri利用時の例外処理

| 状況 | 処理 |
| --- | --- |
| トレーニング未開始 | 開始するか確認 |
| 種目が見つからない | 種目の再指定を求める |
| 種目候補が複数ある | 候補から選択 |
| 重量・回数が不足 | 不足パラメータを確認 |
| 重量が異常値 | 入力内容の確認 |
| 保存失敗 | 記録失敗を通知 |
| 誤記録 | 直前のセットを取り消し可能 |

### 4.6 Siri連携の技術的制約

App Intentsを実装するだけで、任意の自然言語からすべての引数を自由に取得できるわけではない。ロック中の実行可否も端末設定や認証ポリシーに依存する。

そのため、以下を最初の技術検証対象とする。

- 種目名・重量・回数を一度の発話で取得できるか
- AirPodsから操作できるか
- 画面ロック中に記録できるか
- アプリの画面を表示せずに記録できるか
- 日本語・英語それぞれで正常に動作するか
- カスタム種目を認識できるか

一度の発話で複数パラメータを取得できない場合は、現在の種目を保持し、重量と回数だけを入力する方式や、Siriによる対話形式を採用する。

### 4.7 アプリを開かずに操作する入口

コンセプトは「アプリを開かなくても記録できる」。Siri 以外にも、iOS がアプリを開かずに操作できる入口を用意する。

| 入口 | 主な操作 | 必要な iOS |
| --- | --- | --- |
| Siri / ショートカット | セット記録・前回記録の確認・休憩操作 | iOS 16〜 |
| インタラクティブウィジェット（ホーム・ロック画面） | 前回と同じセットを記録、休憩の延長・スキップ | iOS 17〜 |
| コントロールセンター | 前回と同じセットを記録、休憩開始 | iOS 18〜 |
| アクションボタン | 前回と同じセットを記録（声を出しにくいジム向け） | iPhone 15 Pro 以降 |
| Live Activities | 休憩の延長・スキップ | iOS 16.1〜 |

**どの入口も同じ App Intent を使い回す。** Intent は UseCase を呼ぶだけの薄い層にしておけば、入口を増やしても記録のルールは1か所に保たれる（6.2 参照）。

特に `RepeatLastSetIntent`（直前と同じセットを記録）は、パラメータが不要なのでウィジェット・コントロールセンター・アクションボタンのボタン1つで完結する。Siri の弱点（ジムで声を出しにくい）を補う手段として優先度を高くする。

## 5. インターバルタイマー設計

ActivityKitを利用し、ロック画面およびDynamic Islandに休憩時間を表示する。

- Dynamic Island: `Rest 02:14`
- Lock Screen: `Workout / Set 2 / 3 / NEXT SET Bench Press 75 kg × 4 reps / 02:14 / [+30 sec] [Skip]`

| 項目 | 仕様 |
| --- | --- |
| デフォルト休憩時間 | 180秒 |
| 設定単位 | 種目別・ユーザー共通 |
| 開始条件 | セット完了時 |
| 延長 | 30秒単位または任意秒数 |
| 終了通知 | ローカル通知 |
| バックグラウンド | 対応 |
| Siri操作 | 開始・延長・終了 |
| Live Activities | 残り時間・次のセット表示 |

タイマーは毎秒のカウントダウン値を保存するのではなく、終了予定日時を永続化する。

```swift
struct RestTimerState {
    let startedAt: Date
    let endsAt: Date
    let workoutID: UUID
    let exerciseID: UUID
}
```

アプリがバックグラウンドに移行しても、終了予定日時から残り時間を再計算する。タイマー変更時には通知予約とLive Activityも更新する。

バックグラウンドでアプリが常時実行されることを前提にしない。

## 6. システムアーキテクチャ

### 6.1 技術スタック

| 領域 | 技術 |
| --- | --- |
| 言語 | Swift 6 |
| UI | SwiftUI |
| アーキテクチャ | Feature-based Clean Architecture + MVVM |
| 状態管理 | Observation / @Observable |
| 永続化 | SwiftData |
| 並行処理 | Swift Concurrency / Actor |
| 音声操作 | App Intents |
| ショートカット | App Shortcuts |
| グラフ | Swift Charts |
| ロック画面 | ActivityKit |
| Widget | WidgetKit |
| 通知 | UserNotifications |
| 課金 | StoreKit 2 |
| 多言語化 | String Catalog |
| 単体テスト | Swift Testing |
| UIテスト | XCTest |
| CI/CD | GitHub Actions |
| 配布 | TestFlight / App Store |

外部ライブラリへの依存は可能な限り減らし、Apple標準フレームワークを優先する。

### 6.2 アーキテクチャ構成

```
SwiftUI View ─→ ViewModel ─┐
                           ├─→ UseCase ─→ Repository(Protocol) ┄┄ Repository実装 ─→ SwiftData
Siri / Shortcuts ─→ App Intent ─┘
```

重要なのは、**SwiftUIから操作した場合もSiriから操作した場合も、同一のUseCaseを経由する設計にすること。**

ViewModelやApp Intentにビジネスロジックを直接記述しない。

### 6.3 ディレクトリ構成

```
Liftra/
├── App/
│   ├── LiftraApp.swift
│   ├── AppRouter.swift
│   └── DIContainer.swift
│
├── Core/
│   ├── DesignSystem/
│   │   ├── Components/
│   │   ├── Colors/
│   │   └── Typography/
│   ├── Persistence/
│   ├── Localization/
│   ├── Extensions/
│   └── Utilities/
│
├── Features/
│   ├── Home/
│   │   └── Presentation/
│   │
│   ├── Workout/
│   │   ├── Presentation/
│   │   ├── Domain/
│   │   │   ├── Entities/
│   │   │   ├── UseCases/
│   │   │   └── Repositories/
│   │   └── Data/
│   │       ├── Models/
│   │       ├── Mappers/
│   │       └── Repositories/
│   │
│   ├── Exercise/
│   ├── History/
│   ├── Analytics/
│   ├── Routine/
│   ├── RestTimer/
│   ├── Subscription/
│   └── Settings/
│
├── Integrations/
│   ├── AppIntents/
│   │   ├── Intents/
│   │   ├── Entities/
│   │   ├── Queries/
│   │   └── AppShortcuts.swift
│   ├── LiveActivities/
│   └── Notifications/
│
├── Resources/
│   ├── Assets.xcassets
│   ├── Localizable.xcstrings
│   └── exercises.json
│
├── LiftraWidgetExtension/
├── LiftraTests/
└── LiftraUITests/
```

Feature単位で責務を分割する。ただし、Homeのように独自のビジネスロジックを持たない機能には無理にDomain層・Data層を設けない。

### 6.4 主要UseCase

```
StartWorkoutUseCase
FinishWorkoutUseCase
AddExerciseUseCase
RemoveExerciseUseCase
AddSetUseCase
CompleteSetUseCase
UpdateSetUseCase
UndoLastSetUseCase
GetActiveWorkoutUseCase
GetPreviousRecordUseCase
GetWorkoutHistoryUseCase
CalculatePersonalRecordUseCase
CalculateEstimated1RMUseCase
CalculateTrainingVolumeUseCase
StartRestTimerUseCase
ExtendRestTimerUseCase
CreateRoutineUseCase
StartWorkoutFromRoutineUseCase
```

## 7. データベース設計

### 7.1 ER図

```
Exercise 1 ── * WorkoutExercise * ── 1 Workout
WorkoutExercise 1 ── * WorkoutSet
Routine 1 ── * RoutineExercise * ── 1 Exercise
Workout * ── 0..1 Routine（routineID）
```

### 7.2 Exercise（種目マスタ）

| カラム | 型 | 内容 |
| --- | --- | --- |
| id | UUID | 主キー |
| masterKey | String? | 標準種目の固定識別子 |
| name | String | 種目名 |
| muscleGroup | Enum | 主対象部位 |
| secondaryMuscles | Array | 補助対象部位 |
| equipment | Enum | 使用器具 |
| trackingType | Enum | 記録方式 |
| isCustom | Bool | ユーザー作成種目 |
| isArchived | Bool | 非表示状態 |
| defaultRestSeconds | Int? | デフォルト休憩時間 |
| createdAt | Date | 作成日時 |
| updatedAt | Date | 更新日時 |

標準種目は固定識別子を持たせ、表示名を多言語化する。

### 7.3 Workout（トレーニングセッション）

| カラム | 型 | 内容 |
| --- | --- | --- |
| id | UUID | 主キー |
| name | String | トレーニング名 |
| startedAt | Date | 開始日時 |
| finishedAt | Date? | 終了日時 |
| status | Enum | 進行状態 |
| activeExerciseID | UUID? | 現在の種目 |
| routineID | UUID? | 元テンプレート |
| note | String? | メモ |
| createdAt | Date | 作成日時 |
| updatedAt | Date | 更新日時 |

### 7.4 WorkoutExercise（実施種目）

| カラム | 型 | 内容 |
| --- | --- | --- |
| id | UUID | 主キー |
| workoutID | UUID | セッションID |
| exerciseID | UUID | 種目ID |
| exerciseNameSnapshot | String | 記録時点の種目名 |
| sortOrder | Int | 表示順 |
| restSeconds | Int | 休憩秒数 |
| note | String? | メモ |

### 7.5 WorkoutSet（セット記録）

| カラム | 型 | 内容 |
| --- | --- | --- |
| id | UUID | 主キー |
| workoutExerciseID | UUID | 実施種目ID |
| sortOrder | Int | セット順 |
| weightKg | Double? | 重量 |
| reps | Int? | 回数 |
| durationSeconds | Int? | 実施時間 |
| setType | Enum | セット種別 |
| completedAt | Date? | 完了日時 |
| source | Enum | 入力経路 |
| createdAt | Date | 作成日時 |
| updatedAt | Date | 更新日時 |

入力経路を保持することで、将来的にSiri経由の利用割合などを分析できるようにする。

```swift
enum RecordSource: String, Codable {
    case manual
    case siri
    case shortcut
    case appleWatch
    case imported
}
```

### 7.6 Routine / RoutineExercise

テンプレートと実際のトレーニング記録は分離する。

Routineは名称、表示順、作成日時、更新日時を保持する。RoutineExerciseは種目ID、セット数、目標重量、目標回数、休憩時間、表示順を保持する。

テンプレートからトレーニングを開始した場合は、その内容をWorkout側にコピーする。後からテンプレートを変更しても、過去の記録には影響を与えない。

### 7.7 Enum設計

```swift
enum MuscleGroup: String, Codable {
    case chest
    case back
    case shoulders
    case biceps
    case triceps
    case quadriceps
    case hamstrings
    case glutes
    case calves
    case core
    case fullBody
    case other
}

enum Equipment: String, Codable {
    case barbell
    case dumbbell
    case machine
    case cable
    case bodyweight
    case kettlebell
    case other
}

enum TrackingType: String, Codable {
    case weightAndReps
    case repsOnly
    case assistedWeightAndReps
    case duration
}

enum SetType: String, Codable {
    case warmup
    case normal
    case dropSet
    case failure
}

enum WorkoutStatus: String, Codable {
    case inProgress
    case completed
    case cancelled
}
```

## 8. ビジネスロジック

### 8.1 トレーニング状態管理

同時に実施中となるトレーニングは1件に制限する。

すでに実施中のトレーニングがある場合、新しいトレーニングを開始せず、既存セッションへの復帰を促す。

### 8.2 前回記録の取得

対象種目について直近の完了済みトレーニングを取得し、セット順に重量と回数を補完する。

前回記録が存在しない場合は未入力状態とする。ユーザーが値を変更し、完了操作を行った時点で実績として保存する。

### 8.3 自己ベスト判定

自己ベストは以下の指標で管理する。

- 最大重量
- 最大推定1RM
- 1セットの最大ボリューム
- 同じ重量での最大回数

ウォームアップセットは対象外とする。記録の修正・削除時にも再計算を行う。

### 8.4 重複記録対策

Siriと画面操作で同時に記録が行われる可能性があるため、保存処理をActorなどで直列化する。

コマンド単位の識別子を利用できる経路では、同一コマンドの再実行による重複を防ぐ。ただし同じ重量・回数の連続セットは正常な操作として許容する。

## 9. 種目マスタ設計

初期リリース時は主要な筋トレ種目を100種類程度収録する。

| 部位 | 主な収録種目 |
| --- | --- |
| 胸 | ベンチプレス、インクラインプレス、ダンベルフライ |
| 背中 | 懸垂、ラットプルダウン、ベントオーバーロー |
| 肩 | ショルダープレス、サイドレイズ、リアレイズ |
| 腕 | アームカール、ハンマーカール、プレスダウン |
| 脚 | スクワット、レッグプレス、RDL、レッグカール |
| 腹部 | クランチ、プランク、アブローラー |

Siriの種目解決を考慮し、正式名称に加えてエイリアスを保持する。

```json
{
  "id": "barbell_bench_press",
  "names": {
    "ja": "ベンチプレス",
    "en": "Barbell Bench Press"
  },
  "aliases": {
    "ja": ["ベンチ", "バーベルベンチプレス"],
    "en": ["Bench", "Bench Press"]
  },
  "muscleGroup": "chest",
  "equipment": "barbell",
  "trackingType": "weightAndReps"
}
```

## 10. 課金設計

基本的なトレーニング記録は無料とし、継続利用するユーザー向けにProプランを提供する。

### 10.1 無料版・Pro版の比較

| 機能 | Free | Pro |
| --- | --- | --- |
| トレーニング記録 | ○ | ○ |
| 履歴保存 | 無制限 | 無制限 |
| カスタム種目 | ○ | ○ |
| Siri基本記録 | ○ | ○ |
| インターバルタイマー | ○ | ○ |
| Live Activities | ○ | ○ |
| テンプレート | 3件 | 無制限 |
| 成長グラフ | 基本 | 詳細 |
| 部位別分析 | 簡易 | 詳細 |
| 自己ベスト分析 | 基本 | 詳細 |
| CSVエクスポート | ○ | ○ |
| 高度なSiri操作 | ― | ○ |
| iCloud同期（将来） | 未定 | 未定 |

Siriは最大の差別化機能なので、基本操作を無料版でも利用可能にする。ユーザー自身の記録データへのアクセスやエクスポートも制限しない。

### 10.2 価格設定案

| プラン | 価格 | 備考 |
| --- | --- | --- |
| 月額 | ¥480 | 1か月ごと |
| 年額 | ¥3,600 | 月額換算 ¥300 |

### 10.3 収益シミュレーション

全有料ユーザーが月額480円プランの場合の例:

| 項目 | 値 |
| --- | --- |
| 月間アクティブユーザー | 1,000人 |
| 有料転換率 | 3% |
| ストア手数料（仮定） | 15%（Small Business Program）/ 30% |
| 有料ユーザー | 30人 |
| 月間受取額概算（15%） | ¥12,240（目標比 122%） |

税金、返金、年額プランの割引などは考慮しない概算。

### 10.4 課金実装

StoreKit 2を採用する。購入処理、購入状態確認、トランザクション検証、購入復元、サブスクリプション有効期限管理を実装する。

初期リリースでは独自の課金サーバーやRevenueCatを必須としない。購入復元機能も設ける。

## 11. デザインシステム

デザインコンセプトは、**シンプル・モダン・スポーティー**。

装飾よりも重量・回数・成長データの視認性を優先する。

| トークン | Dark | Light |
| --- | --- | --- |
| Background | `#101114` | `#F5F6F8` |
| Surface | `#1C1E23` | `#FFFFFF` |
| Primary | `#B7F76B` | `#357A21` |
| Secondary | `#A1A1AA` | `#71717A` |

| 項目 | 仕様 |
| --- | --- |
| フォント | SF Pro |
| 数値表示 | Tabular Numbers |
| 基本余白 | 4ptベース |
| 画面左右余白 | 16pt |
| カード角丸 | 12〜16pt |
| タップ領域 | 原則44pt以上 |
| テーマ | System / Light / Dark |
| アクセシビリティ | VoiceOver・Dynamic Type |
| 触覚フィードバック | セット完了・タイマー終了等 |

上記の画面および配色はデザインの初期案とし、正式なUIはFigmaで調整する。

## 12. 多言語対応

初期リリースから日本語と英語の両方に対応する。

| 項目 | 対応方法 |
| --- | --- |
| UIテキスト | String Catalog |
| 種目名 | 多言語種目マスタ |
| Siriフレーズ | ロケール別定義 |
| 重量単位 | kg / lb |
| 日付・時間 | Locale準拠 |
| 小数点表記 | Locale準拠 |
| App Store説明文 | 日本語・英語 |

重量は内部的にはkgに統一して保存し、表示時にユーザー設定に応じて変換する。単位変更によって元の記録値が変化しないようにする。

## 13. バックエンド・インフラ設計

### 13.1 初期リリース

完全なローカルファースト構成を採用する。

ログイン、独自API、クラウドDB、LLM APIは不要とする。課金やSiriのシステム側処理を除き、基本記録機能はオフラインで動作する。

### 13.2 将来的なクラウド対応

| フェーズ | 構成 |
| --- | --- |
| Phase 1 | SwiftDataのみ |
| Phase 2 | SwiftData＋CloudKit |
| Phase 3 | 必要に応じてSupabase等を導入 |

SwiftDataは互換性のあるスキーマや必要なCapabilityを設定することでCloudKit同期に対応できる。

Apple製品だけを対象とする間は、ユーザー間のデータ共有などが必要にならない限り、Supabaseを導入しなくてもよい。

AndroidやWebに展開する場合には、共通バックエンドへの移行を検討する。

## 14. 非機能要件

| 項目 | 要件 |
| --- | --- |
| 起動速度 | 通常起動1秒以内を目標 |
| 記録処理 | UI操作から保存完了まで200ms以内を目標 |
| オフライン | 基本記録・閲覧・分析に対応 |
| データ耐久性 | セット完了時に即時永続化 |
| データ移行 | VersionedSchemaによる管理 |
| 同時実行 | 保存処理の競合対策 |
| プライバシー | 筋トレ記録の外部送信なし |
| エラー処理 | 保存失敗時の通知・再試行 |
| データ管理 | CSVエクスポート・全データ削除 |
| セキュリティ | iOS Data Protectionの利用 |
| アカウント | 作成不要 |

ローカル保存のみの場合、アプリ削除や端末故障によってデータが失われる可能性があるため、ユーザーに明示する。将来的にバックアップ・復元機能を追加する。

## 15. テスト設計

### 15.1 単体テスト

Domain層およびUseCaseを中心にテストする。

| テスト対象 | 確認内容 |
| --- | --- |
| トレーニング開始 | 重複開始の防止 |
| セット記録 | 重量・回数の入力検証 |
| 前回記録取得 | 対象種目・セット順の整合性 |
| 1RM計算 | 計算式・境界値 |
| ボリューム計算 | ウォームアップ除外 |
| 自己ベスト | 更新・削除時の再計算 |
| タイマー | 終了日時・延長・再開 |
| 単位変換 | kg/lbの相互変換 |
| 課金 | 有効・期限切れ・未購入 |

### 15.2 結合テスト・UIテスト

トレーニング開始から記録、終了、履歴反映、分析反映までの一連の処理を検証する。

特にSiri経由で登録したデータと通常画面から登録したデータが、同一のルールで処理されることを保証する。

Siri・AirPods・ロック画面・Live Activitiesについては自動テストだけに頼らず、実機テストを必須とする。

## 16. 開発ロードマップ

| フェーズ | 内容 | 工数 |
| --- | --- | --- |
| Phase 0 | Siri技術検証 | 8h |
| Phase 1 | 基盤・データ設計 | 14h |
| Phase 2 | トレーニング記録 | 24h |
| Phase 3 | Siri・タイマー | 20h |
| Phase 4 | 履歴・分析 | 16h |
| Phase 5 | 課金・多言語・UI | 18h |
| Phase 6 | テスト・リリース | 20h |
| **合計** | | **120h** |

生成AIを活用した個人開発を想定した暫定見積もり。Siriの技術検証結果によって変動する。

週10時間なら約12週間で消化する想定（週5h → 24週 / 15h → 8週 / 20h → 6週）。

### Phase 0：技術検証

本格的なUI開発より先に実施する。

最小構成のSwiftUIアプリを作成し、Siriから重量と回数を受け取り、SwiftDataへ保存するところまで実装する。

特にロック画面・AirPods経由での使い勝手を検証し、音声操作の仕様を確定させる。

### Phase 1〜3：コア機能実装

トレーニング記録、テンプレート、種目管理、Siri連携、タイマーを完成させる。

この時点で自身の普段の筋トレに使用し、実際の利用感からUIと音声操作を改善する。

### Phase 4〜6：リリース準備

分析機能、課金、多言語化、デザイン調整、テスト、TestFlight配布、App Store審査提出を実施する。

## 17. 将来的な拡張機能

初期リリース後は、ユーザーの利用状況を確認しながら優先順位を決定する。

| 機能 | 優先度 |
| --- | --- |
| Apple Watchからのセット記録 | 高 |
| iCloudバックアップ・同期 | 高 |
| Apple Health連携 | 高 |
| トレーニングテンプレート共有 | 中 |
| RPE・RIR記録 | 中 |
| スーパーセット | 中 |
| AIによる重量・回数提案 | 中 |
| AIによるトレーニングメニュー生成 | 低 |
| Apple Watchセンサーによる回数検出 | 低 |
| Android版 | 低 |
| SNS・ランキング機能 | 低 |

## 18. 開発方針のまとめ

このアプリは、Siri連携だけを売りにするのではなく、**通常の筋トレ記録アプリとしても完成度が高く、さらに音声操作ができる**という立ち位置を目指す。

技術構成はSwiftUI、SwiftData、App Intents、ActivityKit、StoreKit 2を中心とし、初期段階ではサーバーを持たない。Feature-based Clean Architectureを採用することで、将来的なクラウド化やApple Watch対応にも備える。

なお、今回の設計では配色、最低対応OS、課金価格、開発工数、無料版と有料版の境界については暫定的に決めている。また、Siriの音声操作はまだ実機で検証していない。

**最初に着手するべきなのはSiri連携のPoC開発。** 最大の差別化要素が実用的に機能することを確認してから、本格的なアプリ開発に進む構成とする。
