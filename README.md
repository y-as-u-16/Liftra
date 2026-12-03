# Liftra

**Log your sets without touching your phone.** An iOS strength-training log you can drive with Siri, widgets, and the Action Button.

**スマホを触らずに筋トレを記録する。** Siri・ウィジェット・アクションボタンから記録できる iOS 向け筋トレ記録アプリです。

> Status: Phase 0 — verifying Siri logging (PoC). / 現在 Phase 0（Siri 記録の技術検証）です。

## Features / 特徴

- Log a set by voice: "Log bench press 75 kg for 4 reps in Liftra" / 声でセットを記録
- Same rules whichever entry point you use — app, Siri, widget / どこから操作しても同じ記録ルール
- Local-first: no account, no server, your data stays on your device / アカウント不要・データは端末内のみ

## Tech / 技術

Swift 6 · SwiftUI · SwiftData · App Intents · Swift Testing

## Docs / ドキュメント

| File | Contents |
| --- | --- |
| [docs/design.md](docs/design.md) | Product & technical design (Japanese) / 設計書 |
| [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md) | Layering rules enforced by CI / CI で検査する依存ルール |
| [docs/DEVELOPMENT.md](docs/DEVELOPMENT.md) | Build, test, workflow, TestFlight delivery (CD), Siri verification checklist / ビルド・テスト・開発の流れ・TestFlight 配信・Siri 検証項目 |
| [design/README.md](design/README.md) | App icon: concept, regeneration, constraints / アイコンの意図・再生成・制約 |

## License

[MIT](LICENSE)
