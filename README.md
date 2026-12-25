# 原付ナビ・開拓マップ

日本の第一種原付での日常移動やツーリングに使う、個人向けのiPhoneアプリです。走った道と自分で書き込んだ内容を、通常の地図や白地図で見返せるようにします。

**現在はPhase 0です。** [GitHub Actionsでの検証](https://github.com/KonjoMitsuki/map/actions/runs/51711038615)で共通テスト13件が通り、シミュレータ向けビルドと実機向けの未署名IPA生成に成功しました。起動、実機での測位、署名更新は未確認です。原付経路・音声案内・二段階右折の案内はまだ使えません。

## 構成

- `MopedMap.xcodeproj`、`App/`、`Config/`：iPhone用のSwiftUIアプリ。検証対象はiOS 17以降です。
- `Packages/MopedCore/`：記録、統計、座標変換、SQLite保存、JSONの書き出しと復元を担当するSwift Packageです。
- `.github/workflows/ios.yml`、`scripts/build-ios.sh`：GitHub ActionsとMacで使うビルド手順です。未署名IPAの生成は任意です。

## 開発を始める

**Windows / WSL2** ではUbuntuに[Swift](https://www.swift.org/install/linux/)と `libsqlite3-dev`、`pkg-config` を用意し、リポジトリのルートで次のコマンドを実行します。

```bash
swift test --package-path Packages/MopedCore
```

**iOSビルド**の手順は環境によって異なります。

- WindowsからはGitHub Actionsの「iOS ビルド」を手動で実行します。
- MacではXcode 26系で `MopedMap.xcodeproj` を開き、`MopedMap` スキームとiPhoneシミュレータを選びます。ターミナルから実行するコマンドは `bash scripts/build-ios.sh` です。

詳しくは[ビルド・署名・導入手順](docs/BUILD_GUIDE.md)を参照してください。

## 最初に試す操作

1. 左上の地図名からAppleマップ、地理院標準・淡色、開拓白地図を選びます。Appleマップでは虫眼鏡から施設や住所を検索できます。
2. 現在地ボタンか「記録開始」を押すと位置情報の許可を求めます。記録中は「一時停止」「再開」「終了」を使います。画面をロックしている間の記録は実機試験の対象です。
3. 停車中にペンのメニューからピンを置いたり、指で線を描いたりします。禁止・注意の指定は本人のメモで、経路探索にはまだ反映されません。
4. 時計のアイコンから履歴、測位点数、メモ、バックアップを開きます。地図の選択画面で「走った道だけを白地図で見る」を選ぶと、背景と書き込みを非表示にできます。

走行履歴と書き込みの保存先は端末内です。Appleマップの表示・検索や地理院地図の表示には通信を使います。

書き出したJSONには位置情報が含まれます。実際のログや署名ファイルはリポジトリの外で管理してください。

## ドキュメント

| 内容 | 参照先 |
|---|---|
| ドキュメント | [構成・使い方・導入の図解ガイド](docs/guide.html)（単一HTML） |
| 要件 | [最新仕様](docs/SPEC.md)・[原本 v0.2](moped_map_spec_v0.2.md) |
| 設計 | [構成と保存形式](docs/ARCHITECTURE.md)・[技術選定、費用、規約](docs/DECISIONS.md) |
| 進捗 | [ロードマップ](docs/ROADMAP.md)・[開発ログ](docs/DEV_LOG.md) |
| 検証 | [ビルドガイド](docs/BUILD_GUIDE.md)・[テスト報告](docs/TEST_REPORT.md)・[既知の制約](docs/KNOWN_ISSUES.md) |
| 作業規約 | [AGENTS.md](AGENTS.md) |
