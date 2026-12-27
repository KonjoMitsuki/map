# Tapflow: GitHub標準Macでの単発検証

対象は公開リポジトリの検証ブランチ `test/tapflow-hosted-mac-20261227` のみ。アプリ本体の基準は [2fe1d29](https://github.com/KonjoMitsuki/map/commit/2fe1d2932e2913669c304332f44d5aacd06b04c25937461c2b007940b74f994c)。開発ブランチの既存テストは変更しない。

|区間|この試験の確認方法|
|---|---|
|ビルド|既存 `scripts/build-ios.sh` で共通テストとSimulator向けビルド。署名無し実機IPAではなく `MopedMap.app` を梱包し、その同じ.appを使い捨てSimulatorへインストール。|
|操作|アプリを起動し `map.layers` が表示されるまで待ってタップし、開いたシートの `background.blank` の存在を検証。|
|証跡|単にアプリが起動したことではなく、TapflowのflowログとJUnitの結果で判定。成功時の画面PNG、simctlの画面録画、リレー待受アドレスを短期Actions artifactに残す。|

- [検証workflow](../.github/workflows/tapflow-smoke.yml) の変更を検証ブランチへpushすると起動する。再検証は [GitHub Actionsの同じRun](https://github.com/KonjoMitsuki/map/actions/runs/52040654532) のRe-run jobsでも可能。起動しただけでは成功と数えない。Runner番号や実行結果はリンク先が正本。
- [公式Tapflow CLI v0.38.0のソース確認時点](https://github.com/jo-duchan/tapflow/tree/cf87098be0ff596b7a9b865736c409c15c9c918a)。同バージョンのCLIとrelayを指定。公式の [CI例](https://www.tapflow.dev/automation/ci) は常設relayへのアップロードを例示するが、本実験ではユーザーアカウントや外部relayを用いず同一ジョブ内で完結させる。relayの `listenHost` を127.0.0.1に限定するためライブラリから一時起動。
- 標準 `macos-26` (arm64)、公開repoのみ許可、ジョブ実行上限27分。課金対象のlarger runner、トンネル、公開ブラウザ画面、実機、実アカウント情報、署名は使わない。音声・ネットワーク拡張は対象外。試験fixture以外の位置情報は使用しない。
- 本試験で確認できるのは、GitHubのMac上でTapflowが実際にSimulatorを操作できるかまで。利用者のiPhone、ブラウザからの外部手動操作、音声・実GPSは別試験。