# Posture Guard 開発ルール

- SwiftPM（`Package.swift`）＋ `scripts/build-app.sh` でビルドする。
- コアの姿勢判定ロジックは `Sources/PostureCore/`（Foundationのみ依存）に置き、UI / カメラ / Vision 層と分離する。
- 変更後は `swift test` と `./scripts/build-app.sh` を実行し、テストと署名検証を通す。
- `dist/`、`.build/`、個人の署名証明書情報や秘密情報をコミットしない。
- カメラ映像は完全にMacローカルで処理し、外部送信や録画保存機能を追加する場合はユーザーの明示許可を得る。
