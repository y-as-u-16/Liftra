# Liftra

**A strength-training log built around your own split.** An iOS app for logging sets with last time in view, resting with a Lock Screen timer, and seeing your progress.

**自分の分割法で続ける筋トレ記録。** 前回の記録を見ながらセットを残し、休憩はロック画面で確かめ、成長を分析で振り返れる iOS アプリです。

> Status: Phase 4 — history calendar and analytics. / 現在 Phase 4（履歴カレンダーと分析）です。

## Features / 特徴

- Build your own split, or start from a template (including Full Body for beginners) / 自分の分割法を登録。初心者向けの全身法などのテンプレートからも始められる
- Last time's weight and reps on the logging screen / 記録画面に前回の重量と回数
- Rest timer on the Lock Screen and in the Dynamic Island / 休憩タイマーをロック画面と Dynamic Island に表示
- Analytics: estimated 1RM, personal records, weekly sets by muscle / 分析：推定1RM・自己ベスト・部位ごとの週セット数
- Log by voice with Siri or the Action Button — same rules as in the app / Siri やアクションボタンでも記録（アプリと同じ記録ルール）
- Share a workout as an image with a muscle map, and copy your split as text for AI / 人体図入りの画像で共有。分割法は AI に渡せる文章でコピー
- Local-first: no account, no server, your workouts stay on your device / アカウント不要・記録は端末内のみ

## Tech / 技術

Swift 6 · SwiftUI · SwiftData · App Intents · Swift Testing

## Docs / ドキュメント

| File | Contents |
| --- | --- |
| [docs/design.md](docs/design.md) | Product & technical design (Japanese) / 設計書 |
| [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md) | Layering rules enforced by CI / CI で検査する依存ルール |
| [docs/DEVELOPMENT.md](docs/DEVELOPMENT.md) | Build, test, workflow, TestFlight delivery (CD), Siri verification checklist / ビルド・テスト・開発の流れ・TestFlight 配信・Siri 検証項目 |
| [design/README.md](design/README.md) | App icon: concept, regeneration, constraints / アイコンの意図・再生成・制約 |
| [THIRD_PARTY_LICENSES.md](THIRD_PARTY_LICENSES.md) | Third-party assets and their licenses / 同梱している第三者素材のライセンス |

## License

[MIT](LICENSE). The muscle map illustration is based on third-party MIT-licensed data; see [THIRD_PARTY_LICENSES.md](THIRD_PARTY_LICENSES.md). / 筋肉マップの図は第三者の MIT ライセンスのデータを元にしています。
